// ──────────────────────────────────────────────────────────────────────
// ACA Job Worker — SMS Sender (Service Bus consumer → ACS SMS)
//
// Runs as an Azure Container Apps Job triggered by KEDA Service Bus scaler.
// Reads SMS requests from the "sms-outbound" queue and sends via ACS SMS.
//
// Resiliency:
//   - Peek-lock with auto-renew (MaxAutoLockRenewalDuration = 5 min)
//   - Dead-letter on invalid payload or persistent failure
//   - Graceful shutdown: completes in-flight message before stopping
//   - MaxConcurrentCalls = 5 for parallel processing within a single job
// ──────────────────────────────────────────────────────────────────────

using Azure.Communication.Sms;
using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using System.Text.Json;

namespace AcsPoc.SmsSender;

public class SmsSenderWorker : BackgroundService
{
    private readonly ILogger<SmsSenderWorker> _logger;
    private readonly ServiceBusClient _sbClient;
    private readonly SmsClient _smsClient;
    private readonly string _queueName;
    private readonly string _senderPhone;

    public SmsSenderWorker(
        ILogger<SmsSenderWorker> logger,
        ServiceBusClient sbClient,
        SmsClient smsClient,
        IConfiguration config)
    {
        _logger = logger;
        _sbClient = sbClient;
        _smsClient = smsClient;
        _queueName = config["SERVICEBUS_SMS_QUEUE"] ?? "sms-outbound";
        _senderPhone = config["ACS_SMS_SENDER"]
            ?? throw new InvalidOperationException("ACS_SMS_SENDER is not configured.");
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("Starting SMS sender worker on queue '{Queue}'", _queueName);

        var processor = _sbClient.CreateProcessor(_queueName, new ServiceBusProcessorOptions
        {
            AutoCompleteMessages = false,
            MaxConcurrentCalls = 5,
            MaxAutoLockRenewalDuration = TimeSpan.FromMinutes(5),
            PrefetchCount = 10,
            ReceiveMode = ServiceBusReceiveMode.PeekLock
        });

        processor.ProcessMessageAsync += ProcessMessageAsync;
        processor.ProcessErrorAsync += ProcessErrorAsync;

        await processor.StartProcessingAsync(stoppingToken);

        try
        {
            await Task.Delay(Timeout.Infinite, stoppingToken);
        }
        catch (OperationCanceledException)
        {
            _logger.LogInformation("Shutdown requested — stopping processor...");
        }

        await processor.StopProcessingAsync();
        _logger.LogInformation("SMS sender worker stopped");
    }

    private async Task ProcessMessageAsync(ProcessMessageEventArgs args)
    {
        var body = args.Message.Body.ToString();
        _logger.LogInformation("Processing SMS send request (MessageId={SbMessageId})", args.Message.MessageId);

        try
        {
            var request = JsonSerializer.Deserialize<SmsRequest>(body, new JsonSerializerOptions
            {
                PropertyNameCaseInsensitive = true
            });

            if (request is null || string.IsNullOrWhiteSpace(request.To) || string.IsNullOrWhiteSpace(request.Message))
            {
                _logger.LogWarning("Invalid SMS request in message {SbMessageId} — dead-lettering", args.Message.MessageId);
                await args.DeadLetterMessageAsync(args.Message, "InvalidPayload", "Missing 'to' or 'message' field");
                return;
            }

            _logger.LogInformation("Sending SMS to {To} from {Sender}", request.To, _senderPhone);

            var result = await _smsClient.SendAsync(_senderPhone, request.To, request.Message);

            _logger.LogInformation(
                "SMS sent — To={To}, MessageId={MessageId}, Successful={Success}",
                result.Value.To, result.Value.MessageId, result.Value.Successful);

            if (!result.Value.Successful)
            {
                _logger.LogWarning("SMS delivery failed — To={To}, Error={Error}",
                    result.Value.To, result.Value.ErrorMessage);
            }

            await args.CompleteMessageAsync(args.Message);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Failed to send SMS for message {SbMessageId}. Will be retried by Service Bus.",
                args.Message.MessageId);
            await args.AbandonMessageAsync(args.Message);
        }
    }

    private Task ProcessErrorAsync(ProcessErrorEventArgs args)
    {
        _logger.LogError(args.Exception,
            "Service Bus processor error — Source={Source}, Namespace={Namespace}, Entity={Entity}",
            args.ErrorSource, args.FullyQualifiedNamespace, args.EntityPath);
        return Task.CompletedTask;
    }
}
