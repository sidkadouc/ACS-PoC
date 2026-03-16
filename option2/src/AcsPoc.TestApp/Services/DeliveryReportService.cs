using Azure.Messaging.ServiceBus;
using System.Collections.Concurrent;
using System.Text.Json;

namespace AcsPoc.TestApp.Services;

public record DeliveryReport(
    DateTimeOffset Timestamp,
    string EventType,
    string MessageId,
    string Status,
    string Recipient,
    string? DetailMessage);

public class DeliveryReportService : BackgroundService
{
    private readonly ILogger<DeliveryReportService> _logger;
    private readonly ServiceBusClient _sbClient;
    private readonly string _topicName;
    private readonly string _subscriptionName;
    private readonly ConcurrentQueue<DeliveryReport> _reports = new();

    public event Action? OnReportReceived;

    public DeliveryReportService(
        ILogger<DeliveryReportService> logger,
        ServiceBusClient sbClient,
        IConfiguration config)
    {
        _logger = logger;
        _sbClient = sbClient;
        _topicName = config["SERVICEBUS_TOPIC_NAME"] ?? "acs-events";
        _subscriptionName = config["SERVICEBUS_SUBSCRIPTION_NAME"] ?? "blazor-app";
    }

    public IReadOnlyList<DeliveryReport> GetReports()
    {
        return _reports.Reverse().ToList();
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        _logger.LogInformation(
            "Starting delivery report listener on topic '{Topic}', subscription '{Sub}'",
            _topicName, _subscriptionName);

        var processor = _sbClient.CreateProcessor(_topicName, _subscriptionName, new ServiceBusProcessorOptions
        {
            AutoCompleteMessages = false,
            MaxConcurrentCalls = 1,
            MaxAutoLockRenewalDuration = TimeSpan.FromMinutes(5),
            ReceiveMode = ServiceBusReceiveMode.PeekLock
        });

        processor.ProcessMessageAsync += async args =>
        {
            try
            {
                var body = args.Message.Body.ToString();
                using var doc = JsonDocument.Parse(body);
                var root = doc.RootElement;
                var eventElement = root.ValueKind == JsonValueKind.Array ? root[0] : root;

                var eventType = eventElement.TryGetProperty("eventType", out var et)
                    ? et.GetString() ?? "" : "";
                var data = eventElement.GetProperty("data");
                var messageId = data.TryGetProperty("messageId", out var mid)
                    ? mid.GetString() ?? "" : "";
                var status = data.TryGetProperty("status", out var st)
                    ? st.GetString() ?? "" : "";
                var recipient = data.TryGetProperty("recipient", out var rp)
                    && rp.TryGetProperty("address", out var addr)
                    ? addr.GetString() ?? "" : "";
                var detail = data.TryGetProperty("deliveryStatusDetails", out var dsd)
                    && dsd.TryGetProperty("statusMessage", out var sm)
                    ? sm.GetString() : null;

                var report = new DeliveryReport(
                    DateTimeOffset.UtcNow, eventType, messageId, status, recipient, detail);

                _reports.Enqueue(report);

                // Keep only last 100 reports
                while (_reports.Count > 100) _reports.TryDequeue(out _);

                OnReportReceived?.Invoke();

                _logger.LogInformation("Delivery report: {Status} for {Recipient}", status, recipient);
                await args.CompleteMessageAsync(args.Message);
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Failed to parse delivery report");
                await args.AbandonMessageAsync(args.Message);
            }
        };

        processor.ProcessErrorAsync += args =>
        {
            _logger.LogError(args.Exception, "Service Bus processor error");
            return Task.CompletedTask;
        };

        await processor.StartProcessingAsync(stoppingToken);

        try { await Task.Delay(Timeout.Infinite, stoppingToken); }
        catch (OperationCanceledException) { }

        await processor.StopProcessingAsync();
    }
}
