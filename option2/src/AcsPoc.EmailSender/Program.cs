using AcsPoc.EmailSender;
using Azure.Communication.Email;
using Azure.Identity;
using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

var builder = Host.CreateApplicationBuilder(args);

// ACS EmailClient — Managed Identity
builder.Services.AddSingleton(_ =>
{
    var endpoint = builder.Configuration["ACS_ENDPOINT"]
        ?? throw new InvalidOperationException("ACS_ENDPOINT is not configured.");
    return new EmailClient(new Uri(endpoint), new DefaultAzureCredential());
});

// Service Bus client — Managed Identity
builder.Services.AddSingleton(_ =>
{
    var ns = builder.Configuration["SERVICEBUS_NAMESPACE"]
        ?? throw new InvalidOperationException("SERVICEBUS_NAMESPACE is not configured.");
    return new ServiceBusClient(ns, new DefaultAzureCredential());
});

builder.Services.AddHostedService<EmailSenderWorker>();

var host = builder.Build();
host.Run();
