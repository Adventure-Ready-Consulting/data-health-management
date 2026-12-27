public with sharing class DHM_ReviewPage {
    public String addresses { get; set; }
    public String savedList { get; private set; }
    public List<DuplicateRecordSet> reviewGroups { get; private set; }
    public Id reportId { get; private set; }
    @TestVisible private static Boolean editOverride;
    public Boolean getCanEdit() {
        if (Test.isRunningTest() && editOverride != null) return editOverride;
        return FeatureManagement.checkPermission('DHM_Manage_Review_Recipients');
    }
    public DHM_ReviewPage() {
        savedList = String.join(currentEmails(), '; ');
        addresses = savedList;
        List<Report> reports = [SELECT Id FROM Report WHERE DeveloperName='WCFB_Review_Potential_Duplicate_Contacts' LIMIT 1];
        if (!reports.isEmpty()) reportId = reports[0].Id;
        Datetime startAt = Datetime.newInstance(Date.today().addDays(-59),Time.newInstance(0,0,0,0));
        reviewGroups = [SELECT Id, Name, CreatedDate, RecordCount, DuplicateRule.DeveloperName
            FROM DuplicateRecordSet WHERE CreatedDate >= :startAt AND RecordCount > 1
            AND DuplicateRule.SobjectType = 'Contact' ORDER BY CreatedDate DESC, Id LIMIT 100];
    }
    public static List<String> currentEmails() {
        List<String> result = new List<String>();
        for (DHM_Review_Recipient__c item : new RecipientStore().readList()) {
            if (String.isNotBlank(item.Address__c)) result.add(item.Address__c.trim().toLowerCase());
        }
        return result;
    }
    // Page access is assigned separately. Keep delivery settings private even when
    // different authorized managers or the scheduled job own the recipient rows.
    private without sharing class RecipientStore {
        public List<DHM_Review_Recipient__c> readList() {
            return [SELECT Address__c FROM DHM_Review_Recipient__c ORDER BY Address__c];
        }
        public List<DHM_Review_Recipient__c> lockList() {
            return [SELECT Id, Name, Address__c FROM DHM_Review_Recipient__c FOR UPDATE];
        }
        public void persist(List<DHM_Review_Recipient__c> changes, List<DHM_Review_Recipient__c> removed) {
            if (!changes.isEmpty()) upsert changes;
            if (!removed.isEmpty()) delete removed;
        }
    }
    private PageReference reject(String reason) {
        ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.ERROR,reason));
        return null;
    }
    public PageReference save() {
        if (!getCanEdit()) return reject('You do not have permission to change recipients.');
        Set<String> uniqueEmails = new Set<String>();
        for (String token : (addresses == null ? '' : addresses).split('[,;]')) {
            String email = token.trim().toLowerCase();
            if (email == '') continue;
            if (email.length() > 254 || email.contains('..') || email.startsWith('.') || email.contains('.@') ||
                !Pattern.matches('^[a-z0-9_+.%\\x27-]+@[a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:[.][a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+$',email))
                return reject('Check the email addresses. Separate each address with a comma or semicolon.');
            uniqueEmails.add(email);
        }
        if (uniqueEmails.isEmpty()) return reject('Enter at least one recipient.');
        List<String> next = new List<String>(uniqueEmails);
        next.sort();
        RecipientStore store = new RecipientStore();
        List<DHM_Review_Recipient__c> oldRows = store.lockList();
        if (savedList != String.join(currentEmails(), '; ')) return reject('The list changed. Refresh the page before saving.');
        Savepoint sp = Database.setSavepoint();
        try {
            List<DHM_Review_Recipient__c> changes = new List<DHM_Review_Recipient__c>();
            Map<String,DHM_Review_Recipient__c> previous = new Map<String,DHM_Review_Recipient__c>();
            for (DHM_Review_Recipient__c old : oldRows) previous.put(old.Name,old);
            for (Integer i = 0; i < next.size(); i++) {
                String key = 'Recipient ' + i;
                DHM_Review_Recipient__c row = previous.remove(key);
                if (row == null) row = new DHM_Review_Recipient__c(Name=key);
                if (row.Address__c != next[i]) {
                    row.Address__c = next[i];
                    changes.add(row);
                }
            }
            store.persist(changes,previous.values());
            savedList = String.join(next, '; ');
            addresses = savedList;
            ApexPages.addMessage(new ApexPages.Message(ApexPages.Severity.CONFIRM,'Recipients saved. Changes apply to the next weekly email.'));
        } catch (DmlException e) {
            Database.rollback(sp);
            return reject('Salesforce could not save the list. The previous recipients are unchanged.');
        }
        return null;
    }
}
