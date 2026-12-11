public with sharing class FT_LoanNotificationQueueable implements Queueable, Database.AllowsCallouts {
    private List<FT_LoanNotificationClient.Payload> items;
    public FT_LoanNotificationQueueable(List<FT_LoanNotificationClient.Payload> items) {
        this.items=items==null ? new List<FT_LoanNotificationClient.Payload>() : (List<FT_LoanNotificationClient.Payload>)JSON.deserialize(JSON.serialize(items), List<FT_LoanNotificationClient.Payload>.class);
    }
    public void execute(QueueableContext context) {
        FT_LoanNotificationClient.Outcome result=FT_LoanNotificationClient.send(items);
        // Sanitized operational summary only; no response body, identity, secrets or loan data.
        System.debug(LoggingLevel.INFO,'FT_NOTIFICATION outcome='+result.code+
            ' accepted='+result.accepted+' retryable='+result.retryable+' count='+items.size());
        // No automatic retries, chained jobs, email, DML, or status rollback.
        // AsyncApexJob Completed means execution completed, not delivery succeeded.
    }
}