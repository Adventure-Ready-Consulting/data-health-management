@isTest
private class DHM_RecentContactScanTest {
    @isTest static void groupsAndRepeat() {
        Id ruleId = [SELECT Id FROM DuplicateRule WHERE DeveloperName='WCFB_Exact_DOB' AND SobjectType='Contact' LIMIT 1].Id;
        List<Contact> people = new List<Contact>{
            new Contact(FirstName='One',LastName='DHMScannerA'),
            new Contact(FirstName='Two',LastName='DHMScannerB'),
            new Contact(FirstName='Three',LastName='DHMScannerC')
        };
        insert people;
        Id a=people[0].Id,b=people[1].Id,d=people[2].Id;
        Map<Id,Map<Id,Id>> hits=new Map<Id,Map<Id,Id>>{
            a=>new Map<Id,Id>{b=>ruleId,d=>ruleId},b=>new Map<Id,Id>{a=>ruleId}
        };
        DHM_RecentContactScan.saveNew(hits);
        DHM_RecentContactScan.saveNew(hits);
        System.assertEquals(3,[SELECT COUNT() FROM DuplicateRecordItem WHERE RecordId IN :people]);
        System.assertEquals(3,[SELECT COUNT() FROM Contact WHERE Id IN :people]);
    }
    @isTest static void scheduledWindow() {
        insert new Contact(FirstName='Isolated',LastName='DHMScanUnique2026',Birthdate=Date.newInstance(1983,3,2));
        Test.startTest();
        new DHM_RecentContactScan().execute(null);
        Test.stopTest();
        System.assertEquals(0,[SELECT COUNT() FROM DuplicateRecordItem]);
    }
    @isTest static void rejectBadDates() {
        try {
            new DHM_RecentContactScan(Date.today(),Date.today().addDays(-1));
            System.assert(false);
        } catch (DHM_RecentContactScan.ScanException expected) {
            System.assert(expected.getMessage().contains('interval'));
        }
    }
}
