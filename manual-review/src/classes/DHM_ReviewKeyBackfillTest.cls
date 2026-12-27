@isTest private class DHM_ReviewKeyBackfillTest {
    @isTest static void dateAndPlaceholder() {
        Contact person = new Contact(FirstName='Test', LastName='Review', Birthdate=Date.newInstance(1998,3,2));
        insert person;
        DHM_ReviewKeyBackfill.verifyUpdates(new List<Contact>{new Contact(Id=person.Id, Birthdate_Match_Key__c='1998-03-02')});
        System.assertEquals('1998-03-02',[SELECT Birthdate_Match_Key__c FROM Contact WHERE Id=:person.Id].Birthdate_Match_Key__c);
        new DHM_ReviewKeyBackfill(true).execute(null, new List<Contact>{person});
        person.Birthdate = Date.newInstance(1800,1,1);
        update person;
        System.assertEquals(null,[SELECT Birthdate_Match_Key__c FROM Contact WHERE Id=:person.Id].Birthdate_Match_Key__c);
        Test.startTest();
        Database.executeBatch(new DHM_ReviewKeyBackfill(false),100);
        Test.stopTest();
    }
}
