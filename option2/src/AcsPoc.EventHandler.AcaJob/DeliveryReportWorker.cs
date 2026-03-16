// ──────────────────────────────────────────────────────────────────────
// ACA Job Worker — Email Delivery Report Handler (Service Bus consumer)
//
// Runs as an Azure Container Apps Job triggered by KEDA Service Bus scaler.
// KEDA monitors the topic subscription and spins up job executions.
//
// Resiliency:
//   - Peek-lock with auto-renew (MaxAutoLockRenewalDuration = 5 min)
//   - Dead-letter on processing failure after MaxDeliveryCount
//   - Graceful shutdown: completes in-flight message before stopping
//   - MaxConcurrentCalls = 5 for parallel processing within a single job
// ──────────────────────────────────────────────────────────────────────

using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using System.Text.Json;

namespace AcsPoc.EventHandler.AcaJob;

public class DeliveryReportWorker : BackgroundService
{
    private readonly ILogger<DeliveryReportWorker> _logger;
    private readonly ServiceBusClient _sbClient;
    private readonly string _topicName;
    private readonly string _subscriptionName;

    public DeliveryReportWorker(
        ILogger<DeliveryReportWorker> logger,
        ServiceBusClient sbClient,
        IConfiguration config)
    {
        _logger = logger;
        _sbClient = sbClient;
        _topicName = config["SERVICEBUS_TOPIC_NAME"] ?? "acs-events";
        _subscriptionName = config["SERVICEBUS_SUBSCRIPTION_NAME"] ?? "event-handler";
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation("Starting delivery report worker on topic '{Topic}', subscription '{Sub}'",
            _topicName, _subscriptionName);

        var processor = _sbClient.CreateProcessor(_topicName, _subscriptionName, new ServiceBusProcessorOptions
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
        _logger.LogInformation("Delivery report worker stopped");
    }

    private async Task ProcessMessageAsync(ProcessMessageEventArgs args)
    {
        var body = args.Message.Body.ToString();
        _logger.LogInformation("Processing delivery report (MessageId={SbMessageId})", args.Message.MessageId);

        try
        {
            using var doc = JsonDocument.Parse(body);
            var root = doc.RootElement;

            var eventElement = root.ValueKind == JsonValueKind.Array ? root[0] : root;

            var eventType = eventElement.TryGetProperty("eventType", out var et) ? et.GetString() : null;

            if (eventType != "Microsoft.Communication.EmailDeliveryReportReceived")
            {
                _logger.LogWarning("Unexpected event type: {EventType}", eventType);
                await args.CompleteMessageAsync(args.Message);
                return;
            }

            var data = eventElement.GetProperty("data");
            var messageId = data.TryGetProperty("messageId", out var mid) ? mid.GetString() : "unknown";
            var status = data.TryGetProperty("status", out var st) ? st.GetString() : "unknown";
            var recipient = data.TryGetProperty("recipient", out var rp)
                && rp.TryGetProperty("address", out var addr) ? addr.GetString() : "unknown";

            _logger.LogInformation(
                "Email delivery report: MessageId={MessageId}, Status={Status}, Recipient={Recipient}",
                messageId, status, recipient);

            if (status is "Failed" or "Bounced" or "Suppressed" or "FilteredSpam" or "Quarantined")
            {
                var statusMessage = data.TryGetProperty("deliveryStatusDetails", out var dsd)
                    && dsd.TryGetProperty("statusMessage", out var sm) ? sm.GetString() : null;

                _logger.LogWarning(
                    "Email delivery FAILURE — Status={Status}, MessageId={MessageId}, Recipient={Recipient}, Detail={Detail}",
                    status, messageId, recipient, statusMessage);
            }

            await args.CompleteMessageAsync(args.Message);
        }
        catch (Exception ex)
        {
            _logger.LogError(ex, "Failed to process message {SbMessageId}. Will be retried by Service Bus.",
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
