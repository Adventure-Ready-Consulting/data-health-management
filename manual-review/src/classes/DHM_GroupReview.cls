public with sharing class DHM_GroupReview {
    public DHM_GroupReview(DHM_ReviewPage base) {}
    public class ReviewException extends Exception {}
    public String getReviewRoot() { return URL.getOrgDomainUrl().toExternalForm(); }
    public String getHiddenIds() {
        return String.join(new List<String>(dismissedIds()), ',');
    }
    public String getRequestedGroup() {
        String key = ApexPages.currentPage().getParameters().get('groupId');
        if (String.isBlank(key)) return '';
        try {
            Id value = (Id)key;
            if (value.getSObjectType()==DuplicateRecordSet.SObjectType) return String.valueOf(value);
        } catch (Exception ignored) {}
        return '';
    }
    // One team-wide disposition per set. A changed membership needs a new review.
    private without sharing class Decisions {
        public List<DHM_Review_Decision__c> recent() {
            return [SELECT Name, Member_Ids__c FROM DHM_Review_Decision__c WHERE LastModifiedDate=LAST_N_DAYS:60];
        }
        public void recordChoice(String key, String members) {
            List<DHM_Review_Decision__c> found = [SELECT Id FROM DHM_Review_Decision__c WHERE Name=:key LIMIT 1 FOR UPDATE];
            DHM_Review_Decision__c row = found.isEmpty() ? new DHM_Review_Decision__c(Name=key) : found[0];
            row.Member_Ids__c = members;
            upsert row;
        }
    }
    private static String signature(List<Id> ids) {
        ids.sort();
        return String.join(ids,',');
    }
    public static Set<String> dismissedIds() {
        Map<Id,String> saved = new Map<Id,String>();
        for (DHM_Review_Decision__c row : new Decisions().recent())
            if (String.isNotBlank(row.Member_Ids__c)) saved.put((Id)row.Name,row.Member_Ids__c);
        Map<Id,List<Id>> current = new Map<Id,List<Id>>();
        if (!saved.isEmpty()) {
            Set<Id> keys = saved.keySet();
            for (DuplicateRecordItem item : [SELECT DuplicateRecordSetId, RecordId FROM DuplicateRecordItem WHERE DuplicateRecordSetId IN :keys]) {
                Id key = item.DuplicateRecordSetId;
                if (!current.containsKey(key)) current.put(key,new List<Id>());
                current.get(key).add(item.RecordId);
            }
        }
        Set<String> hidden = new Set<String>();
        for (Id key : current.keySet())
            if (saved.get(key)==signature(current.get(key))) hidden.add(String.valueOf(key));
        return hidden;
    }
    private static List<Id> members(Id groupId) {
        Datetime cutoff = Datetime.newInstance(Date.today().addDays(-59),Time.newInstance(0,0,0,0));
        List<DuplicateRecordSet> found = [SELECT RecordCount FROM DuplicateRecordSet WHERE Id=:groupId
            AND CreatedDate>=:cutoff AND DuplicateRule.SobjectType='Contact' AND RecordCount>1];
        List<Id> ids = new List<Id>();
        for (DuplicateRecordItem item : [SELECT RecordId FROM DuplicateRecordItem WHERE DuplicateRecordSetId=:groupId WITH USER_MODE])
            if (item.RecordId.getSObjectType()==Contact.SObjectType) ids.add(item.RecordId);
        if (found.isEmpty() || ids.size()!=found[0].RecordCount || ids.size()<2)
            throw new ReviewException('This group changed or is no longer available. Refresh the page.');
        return ids;
    }
    @RemoteAction public static Boolean decide(Id groupId, String expected, Boolean dismiss) {
        List<Id> ids = members(groupId);
        if (signature(ids)!=expected || [SELECT COUNT() FROM Contact WHERE Id IN :ids WITH USER_MODE]!=ids.size())
            throw new ReviewException('Group membership changed. Refresh before reviewing.');
        new Decisions().recordChoice(String.valueOf(groupId),dismiss ? expected : null);
        return dismiss;
    }
    @RemoteAction public static Map<String,Object> compare(Id groupId) {
        List<Id> ids = members(groupId);
        String key = signature(ids);
        List<Contact> people = [SELECT Id,Name,AccountId,Account.Name,Birthdate,CreatedDate,Phone,Email
            FROM Contact WHERE Id IN :ids WITH USER_MODE ORDER BY CreatedDate,Id];
        if (people.size()!=ids.size()) throw new ReviewException('Some Contacts are unavailable.');
        Set<Id> accounts = new Set<Id>();
        Set<String> idText = new Set<String>();
        for (Contact person : people) {
            if (person.AccountId!=null) accounts.add(person.AccountId);
            idText.add(String.valueOf(person.Id));
            idText.add(String.valueOf(person.Id).left(15));
        }
        Map<Id,List<String>> names = new Map<Id,List<String>>();
        for (Contact member : [SELECT AccountId,Name FROM Contact WHERE AccountId IN :accounts WITH USER_MODE ORDER BY Name]) {
            if (!names.containsKey(member.AccountId)) names.put(member.AccountId,new List<String>());
            names.get(member.AccountId).add(member.Name);
        }
        Map<Id,AggregateResult> visits = new Map<Id,AggregateResult>();
        for (AggregateResult ar : [SELECT Household__c,COUNT(Id) total,MIN(Visit_Date__c) earliest,MAX(Visit_Date__c) latest
                FROM Food_Bank_Visit__c WHERE Household__c IN :accounts WITH USER_MODE GROUP BY Household__c])
            visits.put((Id)ar.get('Household__c'),ar);
        Map<Id,Integer> appointments = new Map<Id,Integer>();
        for (C501_Appointment_Scheduled__c slot : [SELECT C501_Contact__c,Contact_Id__c FROM C501_Appointment_Scheduled__c
                WHERE Canceled__c=false AND Date__c>=TODAY AND (C501_Contact__c IN :ids OR Contact_Id__c IN :idText) WITH USER_MODE]) {
            Id owner = slot.C501_Contact__c == null ? (Id)slot.Contact_Id__c : slot.C501_Contact__c;
            appointments.put(owner, appointments.containsKey(owner) ? appointments.get(owner)+1 : 1);
        }
        List<Map<String,Object>> rows = new List<Map<String,Object>>();
        for (Contact c : people) {
            AggregateResult v = visits.get(c.AccountId);
            Datetime first = v==null ? null : (Datetime)v.get('earliest');
            Datetime last = v==null ? null : (Datetime)v.get('latest');
            rows.add(new Map<String,Object>{
                'id'=>c.Id,'name'=>c.Name,'dob'=>c.Birthdate==null || c.Birthdate<=Date.newInstance(1800,1,1) ? null : c.Birthdate.format(),
                'created'=>c.CreatedDate.date().format(),'phone'=>c.Phone,'email'=>c.Email,
                'account'=>c.AccountId,'household'=>c.Account.Name,'members'=>names.get(c.AccountId),
                'visits'=>c.AccountId==null ? null : (v==null ? 0 : (Integer)v.get('total')),
                'first'=>first==null ? null : first.date().format(),'last'=>last==null ? null : last.date().format(),
                'appointments'=>appointments.containsKey(c.Id) ? appointments.get(c.Id) : 0
            });
        }
        return new Map<String,Object>{'people'=>rows,'signature'=>key,
            'dismissed'=>dismissedIds().contains(String.valueOf(groupId)),
            'path'=>'/apex/npsp__CON_ContactMerge?'+(ids.size()>3?'searchIds':'mergeIds')+'='+key};
    }
}
