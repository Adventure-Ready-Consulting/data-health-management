// Reports only. A recent Contact can match a Contact of any age.
public with sharing class DHM_RecentContactScan implements Schedulable, Database.Batchable<SObject> {
    private Date firstDay;
    private Date lastDay;
    private static final List<String> PRIORITY = new List<String>{
        'WCFB_Exact_DOB','FoodBank_Contact_Dup_Rule','WCFB_Fuzzy_DOB'
    };
    public class ScanException extends Exception {}
    public DHM_RecentContactScan() {}
    public DHM_RecentContactScan(Date fromDay, Date throughDay) {
        if (fromDay == null || throughDay == null || fromDay > throughDay)
            throw new ScanException('Invalid date interval');
        firstDay = fromDay;
        lastDay = throughDay;
    }
    public void execute(SchedulableContext ctx) {
        launch(Date.today().addDays(-59), Date.today());
    }
    public static Id launch(Date first, Date last) {
        if ([SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name='DHM_RecentContactScan'
             AND JobType='BatchApex' AND Status IN ('Holding','Preparing','Queued','Processing')] > 0)
            throw new ScanException('A scan is already running');
        return Database.executeBatch(new DHM_RecentContactScan(first,last),40);
    }
    public Database.QueryLocator start(Database.BatchableContext ctx) {
        Datetime lower = Datetime.newInstance(firstDay,Time.newInstance(0,0,0,0));
        Datetime upper = Datetime.newInstance(lastDay.addDays(1),Time.newInstance(0,0,0,0));
        return Database.getQueryLocator([SELECT Id FROM Contact
            WHERE CreatedDate >= :lower AND CreatedDate < :upper ORDER BY Id]);
    }
    public void execute(Database.BatchableContext ctx, List<Contact> scope) {
        List<Id> ids = new List<Id>();
        for (Contact person : scope) ids.add(person.Id);
        Map<String,Id> rules = new Map<String,Id>();
        for (DuplicateRule rule : [SELECT Id,DeveloperName FROM DuplicateRule
             WHERE IsActive=true AND SobjectType='Contact' AND DeveloperName IN :PRIORITY])
            rules.put(rule.DeveloperName,rule.Id);
        if (rules.isEmpty()) throw new ScanException('No configured Contact rules are active');
        List<Datacloud.FindDuplicatesResult> results = Datacloud.FindDuplicatesByIds.findDuplicatesByIds(ids);
        if (results.size()!=ids.size()) throw new ScanException('Incomplete duplicate results');
        Map<Id,Map<Id,Id>> matches = new Map<Id,Map<Id,Id>>();
        for (Integer i=0;i<ids.size();i++) {
            if (!results[i].isSuccess()) throw new ScanException('Contact matching failed');
            Map<Id,Id> targets = new Map<Id,Id>();
            for (String name : PRIORITY) {
                if (!rules.containsKey(name)) continue;
                for (Datacloud.DuplicateResult dup : results[i].getDuplicateResults()) {
                    if (dup.getDuplicateRule()!=name) continue;
                    for (Datacloud.MatchResult result : dup.getMatchResults()) {
                        for (Datacloud.MatchRecord match : result.getMatchRecords()) {
                            Id target = (Id)match.getRecord().get('Id');
                            if (target!=ids[i] && target.getSObjectType()==Contact.SObjectType && !targets.containsKey(target))
                                targets.put(target,rules.get(name));
                        }
                    }
                }
            }
            if (!targets.isEmpty()) matches.put(ids[i],targets);
        }
        if (!matches.isEmpty()) saveNew(matches);
    }
    @TestVisible private static void saveNew(Map<Id,Map<Id,Id>> matches) {
        Set<Id> sources = matches.keySet();
        Map<Id,Set<Id>> memberships = new Map<Id,Set<Id>>();
        Set<Id> existing = new Set<Id>();
        for (DuplicateRecordItem item : [SELECT DuplicateRecordSetId FROM DuplicateRecordItem WHERE RecordId IN :sources])
            existing.add(item.DuplicateRecordSetId);
        for (DuplicateRecordItem item : [SELECT DuplicateRecordSetId,RecordId FROM DuplicateRecordItem
             WHERE DuplicateRecordSetId IN :existing]) {
            if (!memberships.containsKey(item.RecordId)) memberships.put(item.RecordId,new Set<Id>());
            memberships.get(item.RecordId).add(item.DuplicateRecordSetId);
        }
        List<DuplicateRecordSet> groups = new List<DuplicateRecordSet>();
        List<Set<Id>> members = new List<Set<Id>>();
        Set<String> seen = new Set<String>();
        for (Id source : sources) {
            Map<Id,Set<Id>> byRule = new Map<Id,Set<Id>>();
            for (Id target : matches.get(source).keySet()) {
                List<String> ends = new List<String>{String.valueOf(source),String.valueOf(target)};
                ends.sort();
                if (!seen.add(String.join(ends,':'))) continue;
                if (memberships.containsKey(source) && memberships.containsKey(target)) {
                    Set<Id> common = memberships.get(source).clone();
                    common.retainAll(memberships.get(target));
                    if (!common.isEmpty()) continue;
                }
                Id ruleId = matches.get(source).get(target);
                if (!byRule.containsKey(ruleId)) byRule.put(ruleId,new Set<Id>{source});
                byRule.get(ruleId).add(target);
            }
            for (Id ruleId : byRule.keySet()) {
                groups.add(new DuplicateRecordSet(DuplicateRuleId=ruleId));
                members.add(byRule.get(ruleId));
            }
        }
        if (groups.isEmpty()) return;
        insert groups;
        List<DuplicateRecordItem> items = new List<DuplicateRecordItem>();
        for (Integer i=0;i<groups.size();i++)
            for (Id person : members[i])
                items.add(new DuplicateRecordItem(DuplicateRecordSetId=groups[i].Id,RecordId=person));
        insert items;
    }
    public void finish(Database.BatchableContext ctx) {}
}
