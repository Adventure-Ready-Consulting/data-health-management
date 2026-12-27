@isTest private class DHM_GroupReviewTest {
    @isTest static void manualReview() {
        Id ruleId=[SELECT Id FROM DuplicateRule WHERE DeveloperName='WCFB_Exact_DOB' LIMIT 1].Id;
        List<Contact> contacts=new List<Contact>();
        for(Integer i=0;i<4;i++) contacts.add(new Contact(FirstName='Review',LastName='Example'+i,Birthdate=Date.newInstance(1991,1,1)));
        insert contacts;
        DuplicateRecordSet g=new DuplicateRecordSet(DuplicateRuleId=ruleId);
        insert g;
        List<DuplicateRecordItem> items=new List<DuplicateRecordItem>();
        for(Contact c:contacts)items.add(new DuplicateRecordItem(RecordId=c.Id,DuplicateRecordSetId=g.Id));
        insert new List<DuplicateRecordItem>{items[0],items[1]};
        Test.setCurrentPage(Page.DHM_DuplicateReview);
        ApexPages.currentPage().getParameters().put('groupId',g.Id);
        DHM_GroupReview ext=new DHM_GroupReview(new DHM_ReviewPage());
        System.assertEquals(g.Id,ext.getRequestedGroup());
        System.assert(ext.getReviewRoot().startsWith('https'));
        Map<String,Object> result=DHM_GroupReview.compare(g.Id);
        String key=(String)result.get('signature');
        System.assert(((String)result.get('path')).contains('?mergeIds='));
        System.assertEquals(true,DHM_GroupReview.decide(g.Id,key,true));
        System.assert(ext.getHiddenIds().contains(g.Id));
        System.assertEquals(false,DHM_GroupReview.decide(g.Id,key,false));
        System.assertEquals('',ext.getHiddenIds());
        DHM_GroupReview.decide(g.Id,key,true);
        insert new List<DuplicateRecordItem>{items[2],items[3]};
        System.assertEquals('',ext.getHiddenIds());
        try { DHM_GroupReview.decide(g.Id,key,true);System.assert(false); }
        catch (DHM_GroupReview.ReviewException expected) {System.assert(expected.getMessage().contains('changed'));}
        System.assert(((String)DHM_GroupReview.compare(g.Id).get('path')).contains('?searchIds='));
        System.assertEquals(4,[SELECT COUNT() FROM Contact WHERE Id IN :contacts]);
    }
}
