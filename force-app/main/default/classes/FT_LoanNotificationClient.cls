public with sharing class FT_LoanNotificationClient {
    public class Payload {
        public String correlationId;
        public String status;
        public String idempotencyKey;
        public Boolean fictional = true;
        public Payload(String correlationId, String status) {
            this.correlationId = correlationId; this.status = status;
            this.idempotencyKey = EncodingUtil.convertToHex(Crypto.generateDigest(
                'SHA-256', Blob.valueOf(correlationId + ':' + status)));
        }
    }
    public class Outcome {
        public String code; public Boolean accepted; public Boolean retryable;
        public Outcome(String code, Boolean accepted, Boolean retryable) {
            this.code=code; this.accepted=accepted; this.retryable=retryable;
        }
    }
    public static Boolean valid(String correlationId, String status) {
        return correlationId != null && Pattern.matches('FT-DEMO-[A-Z0-9-]{1,50}',correlationId)
            && new Set<String>{'Submitted','Under Review','Approved','Rejected'}.contains(status);
    }
    public static Outcome send(List<Payload> items) {
        if (items == null || items.isEmpty() || items.size()>200)
            return new Outcome('INVALID_INPUT',false,false);
        for (Payload item:items) if (item==null || !valid(item.correlationId,item.status)
            || item.fictional!=true) return new Outcome('INVALID_INPUT',false,false);
        // Deliberately fail closed: no runtime callouts in this draft, even if a credential exists.
        if (!Test.isRunningTest()) return new Outcome('DRAFT_DISABLED',false,false);
        HttpRequest req=new HttpRequest();
        req.setEndpoint('callout:FT_Loan_Notification/notifications');
        req.setMethod('POST'); req.setTimeout(10000);
        req.setHeader('Content-Type','application/json');
        List<String> keys=new List<String>(); for(Payload item:items) keys.add(item.idempotencyKey);
        keys.sort();
        req.setHeader('Idempotency-Key',EncodingUtil.convertToHex(Crypto.generateDigest(
            'SHA-256',Blob.valueOf(String.join(keys,':')))));
        req.setBody(JSON.serialize(new Map<String,Object>{'fictional'=>true,'notifications'=>items}));
        HttpResponse res;
        try { res=new Http().send(req); }
        catch (CalloutException ex) { return new Outcome('TRANSPORT_ERROR',false,true); }
        Integer code=res.getStatusCode();
        if(code==400) return new Outcome('BAD_REQUEST',false,false);
        if(code==401 || code==403) return new Outcome('AUTH_ERROR',false,false);
        if(code==429) return new Outcome('RATE_LIMITED',false,true);
        if(code>=500) return new Outcome('REMOTE_ERROR',false,true);
        if(code<200 || code>=300) return new Outcome('HTTP_ERROR',false,false);
        try {
            Map<String,Object> body=(Map<String,Object>)JSON.deserializeUntyped(res.getBody());
            if(body==null || !(body.get('accepted') instanceof Boolean) || (Boolean)body.get('accepted')!=true || body.get('acceptedCount')==null
                || Decimal.valueOf(String.valueOf(body.get('acceptedCount')))!=items.size())
                return new Outcome('MALFORMED_RESPONSE',false,false);
        } catch(Exception ex) { return new Outcome('MALFORMED_RESPONSE',false,false); }
        // Accepted by fictional receiver != delivered to a person.
        return new Outcome('ACCEPTED',true,false);
    }
}