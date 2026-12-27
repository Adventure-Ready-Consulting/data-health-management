# Manual Contact review

This standalone Salesforce DX project is deployed separately from the automated DHM project. Run commands from the manual-review directory. Deploy only this project's components. The digest reads Salesforce Duplicate Record Sets. It never invokes merge services, moves Contacts, or starts either automated duplicate management Flow.

## Review workflow

1. Open the weekly email, then follow a group link into Salesforce. The full report shows all visible Contacts with duplicate items grouped by set. It includes contact details that should stay inside Salesforce.
2. Check names, actual dates of birth, contact details, household membership, visits and appointments. Shared phone numbers or addresses alone cannot establish identity. Independently verify the current records before acting.
3. For records in the same household, authorized reviewers can use Salesforce Compare and Merge when available. Review the surviving Contact and each conflicting field before confirming. No link in this project performs a merge.
4. For different households, stop and involve an administrator. Compare every member on both sides. Each person should have a distinct counterpart before treating entire households as duplicates. A partial match could reflect a move or a split family. Check NPSP household consequences, especially when a Contact is the last household member. Use the organization's NPSP Contact Merge process when appropriate.

The household label is advisory and uses Account IDs. It does not establish whether two households are duplicates or restrict native merge permissions. The automated project's survivor selection, field copying, history objects, delayed Account merge and merge worker do not run here.

## First installation

- Check existing Contact duplicate rule names, order and active automation. The setup files stage two inactive rules. Avoid redeploying these templates over active configuration. Adjust order for the target org.
- Deploy the field and before-save Flow first. Verify the active Flow version. Restrict the key like a birthdate and keep it off page layouts. The key is blank for unknown dates and dates through January 1, 1800.
- Assign DHM Review Key Read to the activating administrator who already has Birthdate access. The matching rule activation checks field visibility.
- Deploy the backfill and test class after Flow activation. Run Database.executeBatch(new DHM_ReviewKeyBackfill(true), 10) for a pilot. Verify Apex Jobs, then run Database.executeBatch(new DHM_ReviewKeyBackfill(false), 150) once. This updates Contacts and runs local automation. Review errors before proceeding. The job leaves existing populated keys alone.
- Activate the matching rules after the backfill finishes. When indexing is complete, activate the Contact duplicate rules with sharing enforced, Allow and Report for create and edit, and no alerts. Prioritize exact name and birthdate, then the existing phone/email rule, then fuzzy first name and exact last name and birthdate. The backfill is not a retrospective duplicate scan.
- Create a restricted report folder with developer name WCFB_Manual_Duplicate_Review. Deploy the report type and report. Share the folder directly with the reviewer as Viewer. Confirm the reviewer can run reports and view duplicate record sets.
- Deploy DHM_ManualReviewDigest and its test. Schedule once as a user in the intended time zone using System.schedule('WCFB Monday Manual Review', '0 0 7 ? * MON', new DHM_ManualReviewDigest(recipientUserId, reportId)). Resolve both IDs in the target org. No recipient address or org-specific IDs are stored here.
- Confirm Scheduled Jobs shows Monday at 7 am. The digest includes Contact rule sets created during the previous Monday through Sunday with at least two records. It skips empty weeks and inactive recipients. The first 100 groups have direct links. Additional groups remain in the full report. There is no attachment, client name, birthdate, email address or phone number in the notification.

## Operation

To pause delivery, remove only the named digest schedule in Scheduled Jobs. To pause new matching, deactivate the two custom duplicate rules first. Existing groups remain available. Do not schedule the parent project's automatic merge Flows as part of this installation.
