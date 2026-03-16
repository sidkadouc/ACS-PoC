namespace AcsPoc.EmailSender;

public record EmailSendRequest(string To, string Subject, string? Body, string? HtmlBody);
