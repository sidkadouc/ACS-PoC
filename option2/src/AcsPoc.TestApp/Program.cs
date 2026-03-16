using AcsPoc.TestApp.Components;
using AcsPoc.TestApp.Services;
using Azure.Identity;
using Azure.Messaging.ServiceBus;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents()
    .AddInteractiveServerComponents();

// Service Bus client — Managed Identity (no connection strings)
builder.Services.AddSingleton(_ =>
{
    var ns = builder.Configuration["SERVICEBUS_NAMESPACE"]
        ?? throw new InvalidOperationException("SERVICEBUS_NAMESPACE is not configured.");
    return new ServiceBusClient(ns, new DefaultAzureCredential());
});

builder.Services.AddSingleton<MessageService>();
builder.Services.AddSingleton<DeliveryReportService>();
builder.Services.AddHostedService(sp => sp.GetRequiredService<DeliveryReportService>());

builder.Services.AddHealthChecks();

var app = builder.Build();

app.UseStaticFiles();
app.UseAntiforgery();
app.MapHealthChecks("/healthz");
app.MapRazorComponents<App>()
    .AddInteractiveServerRenderMode();

app.Run();
