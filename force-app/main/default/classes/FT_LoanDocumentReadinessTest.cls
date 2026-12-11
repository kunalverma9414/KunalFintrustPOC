@IsTest(SeeAllData=false)
private class FT_LoanDocumentReadinessTest {
    private static Loan_Document__c doc(String typeName, Boolean verified) {
        return new Loan_Document__c(Document_Type__c=typeName, Verified__c=verified);
    }

    @IsTest static void homeLoanRequiresFourVerifiedTypes() {
        List<Loan_Document__c> documents = new List<Loan_Document__c>{
            doc('Identity Proof', true), doc('Income Proof', true),
            doc('Address Proof', true), doc('Property Documents', true)
        };
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Home Loan', documents);
        System.assertEquals(true, result.ready);
        System.assertEquals('READY', result.reasonCode);
        System.assertEquals(0, result.missingTypes.size());
    }

    @IsTest static void missingAndUnverifiedDocumentsFailClosed() {
        List<Loan_Document__c> documents = new List<Loan_Document__c>{
            doc('Identity Proof', true), doc('Income Proof', false), doc('Address Proof', true)
        };
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Personal Loan', documents);
        System.assertEquals(false, result.ready);
        System.assertEquals('REQUIRED_DOCUMENTS_MISSING_OR_UNVERIFIED', result.reasonCode);
        System.assertEquals(new List<String>{'Income Proof'}, result.missingTypes);
    }

    @IsTest static void homeLoanRequiresPropertyDocumentsSeparately() {
        List<Loan_Document__c> documents = new List<Loan_Document__c>{
            doc('Identity Proof', true), doc('Income Proof', true),
            doc('Address Proof', true), doc('Address Proof', true)
        };
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Home Loan', documents);
        System.assertEquals(false, result.ready);
        System.assertEquals(new List<String>{'Property Documents'}, result.missingTypes);
    }

    @IsTest static void businessLoanFailsUntilRegistrationTypeExists() {
        List<Loan_Document__c> documents = new List<Loan_Document__c>{
            doc('Identity Proof', true), doc('Income Proof', true), doc('Address Proof', true)
        };
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Business Loan', documents);
        System.assertEquals(false, result.ready);
        System.assert(result.missingTypes.contains('Business Registration'));
    }

    @IsTest static void businessLoanDoesNotTreatHomeLoanProofAsRegistration() {
        List<Loan_Document__c> documents = new List<Loan_Document__c>{
            doc('Identity Proof', true), doc('Income Proof', true),
            doc('Address Proof', true), doc('Property Documents', true)
        };
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Business Loan', documents);
        System.assertEquals(false, result.ready);
        System.assertEquals(new List<String>{'Business Registration'}, result.missingTypes);
    }

    @IsTest static void unsupportedLoanTypeAndNullDocumentsFailClosed() {
        System.assertEquals(false, FT_LoanDocumentReadiness.evaluate('Vehicle Loan', new List<Loan_Document__c>()).ready);
        FT_LoanDocumentReadiness.Result result = FT_LoanDocumentReadiness.evaluate('Personal Loan', null);
        System.assertEquals(false, result.ready);
        System.assertEquals(3, result.missingTypes.size());
    }
}