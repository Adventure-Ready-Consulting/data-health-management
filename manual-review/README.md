# Manual Contact review

This standalone Salesforce DX project is deployed separately from the automated DHM project. Run commands from the manual-review directory. Deploy only this project's components. The digest reads Salesforce Duplicate Record Sets. It never invokes merge services, moves Contacts, or starts either automated duplicate management Flow.

## Review workflow

1. Open the weekly email, then follow a group link into Salesforce. The report shows items reported in the last 60 days grouped by set. It includes contact details that should stay inside Salesforce.
2. Check names, actual dates of birth, contact details, household membership, visits and appointments. Shared phone numbers or addresses alone cannot establish identity. Independently verify the current records before acting.
3. Select Compare on Duplicate Review. Weekly group links open this comparison directly. For verified matches in the same household, Review & Merge opens NPSP Contact Merge in a new tab. Check the selected Contacts, choose the Master Record and review each conflicting field before confirming in NPSP. Refresh Duplicate Review afterward.
4. For different households, stop and involve an administrator. Compare every member on both sides. Each person should have a distinct counterpart before treating entire households as duplicates. A partial match could reflect a move or a split family. Check NPSP household consequences, especially when a Contact is the last household member. Use the organization's NPSP Contact Merge process when appropriate.

Skip for now moves a group to the bottom until refresh. Not a Duplicate hides the entire group for all reviewers and excludes it from future digests. Show dismissed allows restoration. Changed Contact membership reopens a group. The underlying Salesforce report retains dismissed groups.

The household label is advisory and uses Account IDs. It does not establish whether two households are duplicates or restrict native merge permissions. The automated project's survivor selection, field copying, history objects, delayed Account merge and merge worker do not run here.

Deploy DHM_Review_Decision__c, DHM_GroupReview and its test, DHM_ReviewControls, the page and both permission sets before updating the digest. Reviewers need Viewer or Manager access and read access to household, Contact, Food_Bank_Visit__c and C501_Appointment_Scheduled__c data. The merge handoff requires NPSP and separate merge permissions.

## First installation

- Check existing Contact duplicate rule names, order and active automation. The setup files stage two inactive rules. Avoid redeploying these templates over active configuration. Adjust order for the target org.
- Deploy the field and before-save Flow first. Verify the active Flow version. Restrict the key like a birthdate and keep it off page layouts. The key is blank for unknown dates and dates through January 1, 1800.
- Assign DHM Review Key Read to the activating administrator who already has Birthdate access. The matching rule activation checks field visibility.
- Deploy the backfill and test class after Flow activation. Run Database.executeBatch(new DHM_ReviewKeyBackfill(true), 10) for a pilot. Verify Apex Jobs, then run Database.executeBatch(new DHM_ReviewKeyBackfill(false), 150) once. This updates Contacts and runs local automation. Review errors before proceeding. The job leaves existing populated keys alone.
- Activate the matching rules after the backfill finishes. When indexing is complete, activate the Contact duplicate rules with sharing enforced, Allow and Report for create and edit, and no alerts. Prioritize exact name and birthdate, then the existing phone/email rule, then fuzzy first name and exact last name and birthdate. The backfill is not a retrospective duplicate scan.
- Create a restricted report folder with developer name WCFB_Manual_Duplicate_Review. Deploy the report type and report. Share the folder directly with the reviewer as Viewer. Confirm the reviewer can run reports and view duplicate record sets.
- Deploy DHM_ManualReviewDigest and its test. Schedule once as a user in the intended time zone using System.schedule('WCFB Monday Manual Review', '0 0 7 ? * MON', new DHM_ManualReviewDigest(recipientUserId, reportId)). Resolve both IDs in the target org. No recipient address or org-specific IDs are stored here.
- Confirm Scheduled Jobs shows Monday at 7 am. The digest includes Contact rule sets created during the previous Monday through Sunday with at least two records. It skips empty weeks. The first 100 groups have direct links. Additional groups remain in the full report. There is no attachment, client name, birthdate, email address or phone number in the notification.

## Rolling scan

After activating the three rules, deploy DHM_RecentContactScan and DHM_RecentContactScanTest separately. The tests use the org's Contact duplicate rules. Run this once as an administrator in the Pacific time zone.

```apex
DHM_RecentContactScan.launch(Date.today().addDays(-59), Date.today());
System.schedule('WCFB Sunday Manual Review Scan', '0 0 18 ? * SUN', new DHM_RecentContactScan());
```

The weekly job compares Contacts created today and the previous 59 local calendar days with visible Contacts of any age. A manual launch accepts inclusive start and end dates. Use the launcher to prevent overlapping scans. The batch uses the three configured active rules in priority order and writes only DuplicateRecordSet and DuplicateRecordItem records. A group indicates potential matches against the source, not proof of identity between all members.

Existing pairs in any visible group are skipped even after that group ages out of the report. Deleting a group or removing its items can make a pair eligible again. The report window is based on item creation, so older Contacts remain available for comparison. The digest only includes new groups from the prior Monday through Sunday. A failed batch can be rerun safely after addressing any Apex Jobs errors. To pause scans, remove the Sunday schedule separately from the Monday email.

## Duplicate Review tab

Deploy the private DHM Review Recipient object, DHM_ReviewPage and its test, custom permission, Visualforce page, tab and permission sets before the digest. Add DHM_Duplicate_Review to the desired Lightning app navigation. Give trusted managers the Duplicate Review Manager permission set. Duplicate Review Viewer can see addresses and groups but cannot edit delivery. Report folder and record access are separate.

Initialize the list on the tab before scheduling. Save at least one address, separated by commas or semicolons. Save replaces the list and does not send mail. The scheduler reads the list on each run. Each address receives a separate message. Addresses matching active Standard users use Salesforce internal delivery. Other valid addresses, including those without Salesforce access, receive direct email. Remove former staff explicitly. With no stored rows, the original active user supplied to the schedule is the fallback. No recipient data is committed.

## Operation

To pause delivery, remove only the named digest schedule in Scheduled Jobs. To pause new matching, deactivate the two custom duplicate rules first. Existing groups remain available. Do not schedule the parent project's automatic merge Flows as part of this installation.
