using AcsPoc.EventHandler.AcaJob;
using Azure.Identity;
using Azure.Messaging.ServiceBus;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;

var builder = Host.CreateApplicationBuilder(args);

// Service Bus client — Managed Identity (no connection strings)
builder.Services.AddSingleton(_ =>
{
    var ns = builder.Configuration["SERVICEBUS_NAMESPACE"]
        ?? throw new InvalidOperationException("SERVICEBUS_NAMESPACE is not configured.");
    return new ServiceBusClient(ns, new DefaultAzureCredential());
});

// Reads from acs-events topic, event-handler subscription
builder.Services.AddHostedService<DeliveryReportWorker>();

var host = builder.Build();
host.Run();
