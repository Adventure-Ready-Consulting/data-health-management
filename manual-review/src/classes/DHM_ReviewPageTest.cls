@isTest private class DHM_ReviewPageTest {
    @isTest static void editList() {
        DHM_ReviewPage.editOverride = true;
        DHM_ReviewPage page = new DHM_ReviewPage();
        page.addresses = ' One@example.org, two@example.org; ONE@example.org; ';
        page.save();
        System.assertEquals('one@example.org; two@example.org',new DHM_ReviewPage().savedList);
        DHM_ReviewPage stale = new DHM_ReviewPage();
        page.addresses = 'two@example.org';
        page.save();
        stale.addresses = 'stale@example.org';
        stale.save();
        System.assertEquals('two@example.org',new DHM_ReviewPage().savedList);
        page.addresses = 'invalid email';
        page.save();
        page.addresses = '; ,';
        page.save();
        System.assertEquals('two@example.org',new DHM_ReviewPage().savedList);
        DHM_ReviewPage.editOverride = false;
        page.addresses = 'other@example.org';
        page.save();
        System.assertEquals('two@example.org',new DHM_ReviewPage().savedList);
        System.assertEquals(0,Limits.getEmailInvocations());
    }
}
