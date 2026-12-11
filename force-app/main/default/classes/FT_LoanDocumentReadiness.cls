/**
 * Local Module 4B policy evaluator. Pure evaluation only: it performs no DML,
 * sends no notifications, and never changes the existing manual Documents_Verified__c field.
 * The Loan_Type__c comparisons use the exact active values verified in Setup:
 * Home Loan, Business Loan, Personal Loan. Business Loan remains fail-closed until
 * Business Registration is added to Document_Type__c through separately approved metadata.
 */
public inherited sharing class FT_LoanDocumentReadiness {
    public class Result {
        @AuraEnabled public Boolean ready { get; set; }
        @AuraEnabled public List<String> missingTypes { get; set; }
        @AuraEnabled public String reasonCode { get; set; }
        public Result(Boolean isReady, List<String> missing, String reason) {
            ready = isReady;
            missingTypes = missing;
            reasonCode = reason;
        }
    }

    /**
     * Home Loan requires Identity, Income, Address and Property documents.
     * Personal Loan requires Identity, Income and Address documents.
     * Business Loan requires Identity, Income, Address and Business Registration. The last
     * type is not currently in Document_Type__c, so that loan type fails closed.
     */
    public static Result evaluate(String loanType, List<Loan_Document__c> documents) {
        Set<String> requiredTypes = new Set<String>{'Identity Proof', 'Income Proof', 'Address Proof'};
        if (loanType == 'Home Loan') {
            requiredTypes.add('Property Documents');
        } else if (loanType == 'Business Loan') {
            requiredTypes.add('Business Registration');
        } else if (loanType != 'Personal Loan') {
            return new Result(false, new List<String>(), 'UNSUPPORTED_LOAN_TYPE');
        }

        Set<String> verifiedTypes = new Set<String>();
        if (documents != null) {
            for (Loan_Document__c documentRecord : documents) {
                if (documentRecord != null && documentRecord.Verified__c == true
                    && documentRecord.Document_Type__c != null) {
                    verifiedTypes.add(documentRecord.Document_Type__c);
                }
            }
        }

        List<String> missing = new List<String>();
        for (String requiredType : requiredTypes) {
            if (!verifiedTypes.contains(requiredType)) missing.add(requiredType);
        }
        missing.sort();
        String reason = missing.isEmpty() ? 'READY' : 'REQUIRED_DOCUMENTS_MISSING_OR_UNVERIFIED';
        return new Result(missing.isEmpty(), missing, reason);
    }
}