using Azure.Communication.Email;
using Azure.Identity;
using AcsPoC.CommsApi;

var builder = WebApplication.CreateBuilder(args);

// ACS EmailClient — Managed Identity (no access keys)
builder.Services.AddSingleton(_ =>
{
    var endpoint = builder.Configuration["ACS_ENDPOINT"]
        ?? throw new InvalidOperationException("ACS_ENDPOINT is not configured.");
    return new EmailClient(new Uri(endpoint), new DefaultAzureCredential());
});

builder.Services.AddHealthChecks();

var app = builder.Build();

app.MapHealthChecks("/healthz");

app.MapPost("/api/email/send", async (EmailSendRequest request, EmailClient emailClient, ILogger<Program> logger) =>
{
    if (string.IsNullOrWhiteSpace(request.To) || string.IsNullOrWhiteSpace(request.Subject))
        return Results.BadRequest(new { error = "Provide 'to' and 'subject'." });

    var sender = builder.Configuration["ACS_EMAIL_SENDER"]
        ?? "DoNotReply@mail.devandrun.com";

    logger.LogInformation("Sending email to {To} from {Sender}", request.To, sender);

    var emailMessage = new EmailMessage(
        senderAddress: sender,
        recipientAddress: request.To,
        content: new EmailContent(request.Subject)
        {
            PlainText = request.Body,
            Html = request.HtmlBody
        });

    var operation = await emailClient.SendAsync(Azure.WaitUntil.Started, emailMessage);

    return Results.Accepted(value: new
    {
        operationId = operation.Id,
        status = operation.Value.Status.ToString(),
        message = "Email queued. Delivery report arrives via Event Grid → Service Bus → ACA Job."
    });
});

app.Run();
