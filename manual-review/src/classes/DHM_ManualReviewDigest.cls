// Standalone notifications. Never start the DHM merge flow or write to CRM records.
public with sharing class DHM_ManualReviewDigest implements Schedulable {
    private Id recipientId;
    private Id reportId;
    public DHM_ManualReviewDigest(Id recipient, Id report) {
        recipientId = recipient;
        reportId = report;
    }
    public void execute(SchedulableContext ctx) {
        Date monday = Date.today();
        sendForWindow(monday.addDays(-7), monday);
    }

    @TestVisible private void sendForWindow(Date fromDay, Date untilDay) {
        Datetime lower = Datetime.newInstance(fromDay, Time.newInstance(0,0,0,0));
        Datetime upper = Datetime.newInstance(untilDay, Time.newInstance(0,0,0,0));
        Set<String> hidden = DHM_GroupReview.dismissedIds();
        List<DuplicateRecordSet> groups = [
            SELECT Id, Name, CreatedDate, RecordCount, DuplicateRule.DeveloperName
            FROM DuplicateRecordSet
            WHERE CreatedDate >= :lower AND CreatedDate < :upper
            AND RecordCount > 1 AND DuplicateRule.SobjectType = 'Contact'
            AND Id NOT IN :hidden
            ORDER BY CreatedDate DESC, Id
        ];
        if (groups.isEmpty()) return;
        List<Messaging.SingleEmailMessage> messages = prepare(groups, fromDay, untilDay);
        if (!messages.isEmpty()) Messaging.sendEmail(messages);
    }

    @TestVisible private List<Messaging.SingleEmailMessage> prepare(List<DuplicateRecordSet> groups, Date fromDay, Date untilDay) {
        List<String> emails = DHM_ReviewPage.currentEmails();
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        Messaging.SingleEmailMessage template = compose(groups, fromDay, untilDay);
        if (emails.isEmpty()) {
            // Compatibility for orgs that have not initialized the settings yet.
            if ([SELECT COUNT() FROM User WHERE Id=:recipientId AND IsActive=true] == 1) messages.add(template);
            return messages;
        }
        Map<String,Id> active = new Map<String,Id>();
        for (User u : [SELECT Id,Email FROM User WHERE Email IN :emails AND IsActive=true AND UserType='Standard'])
            active.put(u.Email.toLowerCase(),u.Id);
        for (String address : emails) {
            Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
            if (active.containsKey(address)) message.setTargetObjectId(active.get(address));
            else message.setToAddresses(new List<String>{address});
            message.setSaveAsActivity(false);
            message.setSubject(template.getSubject());
            message.setHtmlBody(template.getHtmlBody());
            messages.add(message);
        }
        return messages;
    }

    @TestVisible private Messaging.SingleEmailMessage compose(List<DuplicateRecordSet> groups, Date fromDay, Date untilDay) {
        String root = URL.getOrgDomainUrl().toExternalForm() + '/lightning/r/';
        String body = render(groups, root, fromDay, untilDay.addDays(-1));
        Messaging.SingleEmailMessage mail = new Messaging.SingleEmailMessage();
        mail.setTargetObjectId(recipientId);
        mail.setSaveAsActivity(false);
        mail.setSubject('Weekly contact review | ' + groups.size() + ' new duplicate groups');
        mail.setHtmlBody(body);
        return mail;
    }

    @TestVisible private String render(List<DuplicateRecordSet> groups, String root, Date firstDay, Date lastDay) {
        String body = '<div style="font-family:Arial,sans-serif;color:#19374a;max-width:640px">' +
            '<h2>Weekly contact review</h2><p>' + firstDay.format() + ' through ' + lastDay.format() +
            '</p><p><b>' + groups.size() + ' new groups</b> may contain duplicate contacts. ' +
            'Review each group in Salesforce. No records have been merged by this digest.</p>' +
            '<p><a href="' + root + 'Report/' + reportId + '/view">Open the full duplicate report</a></p>';
        Set<Id> ids = new Set<Id>();
        for (DuplicateRecordSet groupRow : groups) {
            if (ids.size() == 100) break;
            ids.add(groupRow.Id);
        }
        List<DuplicateRecordItem> links = [SELECT DuplicateRecordSetId, RecordId FROM DuplicateRecordItem
            WHERE DuplicateRecordSetId IN :ids LIMIT 10000];
        Set<Id> contacts = new Set<Id>();
        for (DuplicateRecordItem link : links) contacts.add(link.RecordId);
        Map<Id,Contact> people = new Map<Id,Contact>([SELECT AccountId FROM Contact WHERE Id IN :contacts]);
        Map<Id,Set<Id>> households = new Map<Id,Set<Id>>();
        Map<Id,Integer> totals = new Map<Id,Integer>();
        for (DuplicateRecordItem link : links) {
            Id key = link.DuplicateRecordSetId;
            Contact person = people.get(link.RecordId);
            if (person == null || person.AccountId == null) continue;
            if (!households.containsKey(key)) {
                households.put(key, new Set<Id>());
                totals.put(key, 0);
            }
            households.get(key).add(person.AccountId);
            totals.put(key, totals.get(key)+1);
        }
        Integer shown = 0;
        for (DuplicateRecordSet item : groups) {
            if (++shown > 100) {
                body += '<p>Showing the newest 100 groups. Open the full report for all groups.</p>';
                break;
            }
            String rule = item.DuplicateRule == null ? '' : item.DuplicateRule.DeveloperName;
            String reason = rule == 'WCFB_Exact_DOB' ? 'Same first name, last name and birthdate' :
                rule == 'WCFB_Fuzzy_DOB' ? 'Similar first name, same last name and birthdate' :
                rule == 'FoodBank_Contact_Dup_Rule' ? 'Similar name with matching phone or email' :
                'Check the matching rule and contact details in Salesforce';
            String scopeLabel = totals.get(item.Id) != item.RecordCount ? 'Confirm household membership' :
                households.get(item.Id).size() > 1 ? 'Different households — administrator review' : 'Same household';
            body += '<p style="border-top:1px solid #d4dfe4;padding:12px 0"><b>' +
                item.Name.escapeHtml4() + ' &mdash; ' + item.RecordCount + ' contacts</b><br/>' +
                scopeLabel + '<br/>' + reason + '<br/><a href="' + URL.getOrgDomainUrl().toExternalForm() +
                '/apex/DHM_DuplicateReview?groupId=' + item.Id + '">Compare this group</a></p>';
        }
        return body + '<p>Check household members, visits and appointments before opening NPSP Contact Merge. ' +
            'If the households differ or you are unsure, leave the records separate for an administrator.</p></div>';
    }
}
