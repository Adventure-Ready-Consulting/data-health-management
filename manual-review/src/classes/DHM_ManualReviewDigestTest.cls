@isTest
private class DHM_ManualReviewDigestTest {
    @isTest static void quietWeek() {
        DHM_ManualReviewDigest digest = new DHM_ManualReviewDigest(UserInfo.getUserId(), null);
        Test.startTest();
        digest.execute(null);
        System.assertEquals(0, Limits.getEmailInvocations());
        Test.stopTest();
    }

    @isTest static void linksOnly() {
        DHM_ManualReviewDigest digest = new DHM_ManualReviewDigest(UserInfo.getUserId(), '00O000000000001');
        DuplicateRecordSet sample = (DuplicateRecordSet)JSON.deserialize(
            '{"Id":"0GK000000000001","Name":"DS-001","RecordCount":2,"DuplicateRule":{"DeveloperName":"WCFB_Exact_DOB"}}',
            DuplicateRecordSet.class);
        String html = digest.compose(new List<DuplicateRecordSet>{sample},
            Date.today().addDays(-7), Date.today()).getHtmlBody();
        System.assert(html.contains('Confirm household membership'));
        System.assert(html.contains('/apex/DHM_DuplicateReview?groupId=0GK000000000001'));
        System.assert(html.contains('Report/00O000000000001'));
        System.assert(html.contains('Same first name'));
        System.assert(!html.contains('/merge'));
        List<DuplicateRecordSet> groups = new List<DuplicateRecordSet>{sample};
        System.assertEquals(1,digest.prepare(groups,Date.today().addDays(-7),Date.today()).size());
        insert new List<DHM_Review_Recipient__c>{
            new DHM_Review_Recipient__c(Name='Recipient 0',Address__c=UserInfo.getUserEmail()),
            new DHM_Review_Recipient__c(Name='Recipient 1',Address__c='additional@example.org')
        };
        System.assertEquals(2,digest.prepare(groups,Date.today().addDays(-7),Date.today()).size());
        System.assertEquals(0,Limits.getEmailInvocations());
    }
}
