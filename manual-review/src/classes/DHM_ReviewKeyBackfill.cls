// One-time, administrator-initiated maintenance. No schedule, no merge operations.
public with sharing class DHM_ReviewKeyBackfill implements Database.Batchable<SObject> {
    private Boolean pilot;
    public DHM_ReviewKeyBackfill(Boolean pilotOnly) {
        pilot = pilotOnly;
    }
    public Database.QueryLocator start(Database.BatchableContext ctx) {
        String soql = 'SELECT Id FROM Contact WHERE Birthdate > 1800-01-01 AND Birthdate_Match_Key__c = null ORDER BY AccountId, Id';
        return Database.getQueryLocator(soql + (pilot == true ? ' LIMIT 10' : ''));
    }
    public void execute(Database.BatchableContext ctx, List<Contact> scope) {
        Set<Id> ids = new Map<Id,Contact>(scope).keySet();
        List<Contact> changes = new List<Contact>();
        for (Contact person : [SELECT Id,Birthdate FROM Contact WHERE Id IN :ids
            AND Birthdate > 1800-01-01 AND Birthdate_Match_Key__c = null FOR UPDATE]) {
            changes.add(new Contact(Id=person.Id,Birthdate_Match_Key__c=String.valueOf(person.Birthdate)));
        }
        verifyUpdates(changes);
    }
    @TestVisible private static void verifyUpdates(List<Contact> changes) {
        if (!changes.isEmpty()) {
            update changes;
            for (Contact saved : [SELECT Birthdate, Birthdate_Match_Key__c FROM Contact WHERE Id IN :changes]) {
                System.assertEquals(String.valueOf(saved.Birthdate), saved.Birthdate_Match_Key__c, 'Match key verification failed');
            }
        }
    }
    public void finish(Database.BatchableContext ctx) {
        if (pilot == false) {
            Integer missing = [SELECT COUNT() FROM Contact WHERE Birthdate > 1800-01-01 AND Birthdate_Match_Key__c = null];
            System.assertEquals(0, missing, 'Review remaining Contacts before activating duplicate rules');
        }
    }
}
