using Azure.Messaging.ServiceBus;
using System.Text.Json;

namespace AcsPoc.TestApp.Services;

public class MessageService
{
    private readonly ServiceBusClient _sbClient;
    private readonly string _emailQueue;
    private readonly string _smsQueue;

    public MessageService(ServiceBusClient sbClient, IConfiguration config)
    {
        _sbClient = sbClient;
        _emailQueue = config["SERVICEBUS_EMAIL_QUEUE"] ?? "email-outbound";
        _smsQueue = config["SERVICEBUS_SMS_QUEUE"] ?? "sms-outbound";
    }

    public async Task<string> SendEmailAsync(string to, string subject, string? body, string? htmlBody)
    {
        await using var sender = _sbClient.CreateSender(_emailQueue);

        var payload = JsonSerializer.Serialize(new { To = to, Subject = subject, Body = body, HtmlBody = htmlBody });
        var msg = new ServiceBusMessage(payload)
        {
            ContentType = "application/json",
            Subject = "email-send-request",
            MessageId = Guid.NewGuid().ToString()
        };

        await sender.SendMessageAsync(msg);
        return msg.MessageId;
    }

    public async Task<string> SendSmsAsync(string to, string message)
    {
        await using var sender = _sbClient.CreateSender(_smsQueue);

        var payload = JsonSerializer.Serialize(new { To = to, Message = message });
        var msg = new ServiceBusMessage(payload)
        {
            ContentType = "application/json",
            Subject = "sms-send-request",
            MessageId = Guid.NewGuid().ToString()
        };

        await sender.SendMessageAsync(msg);
        return msg.MessageId;
    }
}
