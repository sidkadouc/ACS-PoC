// ──────────────────────────────────────────────────────────────────────
// ACA Job Worker — Email Sender (Service Bus consumer → ACS Email)
//
// Runs as an Azure Container Apps Job triggered by KEDA Service Bus scaler.
// Reads email requests from the "email-outbound" queue and sends via ACS.
//
// Resiliency:
//   - Peek-lock with auto-renew (MaxAutoLockRenewalDuration = 5 min)
//   - Dead-letter on processing failure after MaxDeliveryCount (queue-level)
//   - Graceful shutdown: completes in-flight message before stopping
//   - MaxConcurrentCalls = 5 for parallel processing within a single job
// ──────────────────────────────────────────────────────────────────────

using Azure.Communication.Email;
using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using System.Text.Json;

namespace AcsPoc.EmailSender;

public class EmailSenderWorker : BackgroundService
{
    private readonly ILogger<EmailSenderWorker> _logger;
    private readonly ServiceBusClient _sbClient;
    private readonly EmailClient _emailClient;
    private readonly string _queueName;
    private readonly string _defaultSender;

    public EmailSenderWorker(
        ILogger<EmailSenderWorker> logger,
        ServiceBusClient sbClient,
        EmailClient emailClient,
        IConfiguration config)
    {
        _logger = logger;
        _sbClient = sbClient;
        _emailClient = emailClient;
        _queueName = config["SERVICEBUS_OUTBOUND_QUEUE"] ?? "email-outbound";
        _defaultSender = config["ACS_EMAIL_SENDER"] ?? "DoNotReply@mail.devandrun.com";
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("Starting email sender worker on queue '{Queue}'", _queueName);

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
        _logger.LogInformation("Email sender worker stopped");
    }

    private async Task ProcessMessageAsync(ProcessMessageEventArgs args)
    {
        var body = args.Message.Body.ToString();
        _logger.LogInformation("Processing email send request (MessageId={SbMessageId})", args.Message.MessageId);

        try
        {
            var request = JsonSerializer.Deserialize<EmailSendRequest>(body, new JsonSerializerOptions
            {
                PropertyNameCaseInsensitive = true
            });

            if (request is null || string.IsNullOrWhiteSpace(request.To) || string.IsNullOrWhiteSpace(request.Subject))
            {
                _logger.LogWarning("Invalid email request in message {SbMessageId} — dead-lettering", args.Message.MessageId);
                await args.DeadLetterMessageAsync(args.Message, "InvalidPayload", "Missing 'to' or 'subject' field");
                return;
            }

            var emailMessage = new EmailMessage(
                senderAddress: _defaultSender,
                recipientAddress: request.To,
                content: new EmailContent(request.Subject)
                {
                    PlainText = request.Body,
                    Html = request.HtmlBody
                });

            _logger.LogInformation("Sending email to {To} from {Sender}", request.To, _defaultSender);

            var operation = await _emailClient.SendAsync(Azure.WaitUntil.Started, emailMessage);

            _logger.LogInformation(
                "Email sent — OperationId={OperationId}, Status={Status}, Recipient={To}",
                operation.Id, operation.Value.Status, request.To);

            await args.CompleteMessageAsync(args.Message);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Failed to send email for message {SbMessageId}. Will be retried by Service Bus.",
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
