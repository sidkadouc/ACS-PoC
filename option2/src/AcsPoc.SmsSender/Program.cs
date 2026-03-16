using AcsPoc.SmsSender;
using Azure.Communication.Sms;
using Azure.Identity;
using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

var builder = Host.CreateApplicationBuilder(args);

// ACS SmsClient — Managed Identity
builder.Services.AddSingleton(_ =>
{
    var endpoint = builder.Configuration["ACS_ENDPOINT"]
        ?? throw new InvalidOperationException("ACS_ENDPOINT is not configured.");
    return new SmsClient(new Uri(endpoint), new DefaultAzureCredential());
});

// Service Bus client — Managed Identity
builder.Services.AddSingleton(_ =>
{
    var ns = builder.Configuration["SERVICEBUS_NAMESPACE"]
        ?? throw new InvalidOperationException("SERVICEBUS_NAMESPACE is not configured.");
    return new ServiceBusClient(ns, new DefaultAzureCredential());
});

builder.Services.AddHostedService<SmsSenderWorker>();

var host = builder.Build();
host.Run();
