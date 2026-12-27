window.startDhmReview = function(root, requested, hidden, compare, decide) {
    'use strict';
    const byId = id => document.getElementById(id);
    const status = byId('reviewStatus');
    const toggle = byId('toggleDismissed');
    const rows = Array.from(document.querySelectorAll('tr[data-group]'));
    const dismissed = new Set(hidden.split(',').filter(Boolean));
    let showAll = false;
    const el = (tag, text, cls) => {
        const node = document.createElement(tag);
        if (text != null) node.textContent = text;
        if (cls) node.className = cls;
        return node;
    };
    const button = (label, fn) => {
        const b = el('button', label, 'slds-button slds-button_neutral');
        b.type = 'button';
        b.onclick = fn;
        return b;
    };
    const link = (label, url) => {
        const a = el('a', label);
        a.target = '_blank';
        a.rel = 'noopener noreferrer';
        a.href = root + url;
        return a;
    };
    function close(row) {
        if (row.detail) row.detail.remove();
        row.detail = null;
        row.querySelector('button').setAttribute('aria-expanded','false');
    }
    function refresh() {
        let count = 0;
        rows.forEach(row => {
            const done = dismissed.has(row.dataset.group);
            if (done) count++;
            row.style.display = done && !showAll ? 'none' : '';
            if (row.style.display === 'none') close(row);
            row.querySelector('button').textContent = row.detail ? 'Collapse' : done ? 'Dismissed' : 'Compare';
        });
        toggle.textContent = (showAll ? 'Hide dismissed' : 'Show dismissed') + ' (' + count + ')';
        status.textContent = (rows.length-count) + ' open';
    }
    function remote(action, args, callback) {
        Visualforce.remoting.Manager.invokeAction(action, ...args, (value,event) => {
            if (!event.status) {
                callback(null);
                return;
            }
            callback(value);
        }, {escape:false,timeout:60000});
    }
    function display(row, box, result) {
        const id = row.dataset.group;
        const people = result.people;
        const done = result.dismissed;
        if (done) { dismissed.add(id); showAll = true; } else dismissed.delete(id);
        refresh();
        box.replaceChildren();
        const different = people.some(p => !p.account || p.account !== people[0].account);
        if (different) {
            const warning = el('p','Different or missing households. Compare every member before proceeding. Merging the last Contact in a household can also merge the household. Ask an administrator to review.',
                'slds-p-around_small slds-m-bottom_small');
            warning.style.cssText = 'border-left:4px solid #b65d00;background:#fff3df;color:#633700;white-space:normal';
            box.append(warning);
        }
        const table = el('table',null,'slds-table slds-table_bordered slds-table_cell-buffer');
        const body = el('tbody');
        table.append(body);
        const fields = [['Contact','name'],['Birthdate','dob'],['Household','household'],['Household members','members'],
            ['Household visits','visits'],['First visit','first'],['Last visit','last'],['Appointments from today','appointments'],
            ['Contact created','created'],['Phone','phone'],['Email','email']];
        fields.forEach(([label,field]) => {
            const tr = el('tr');
            const th = el('th',label);
            th.scope = 'row';
            tr.append(th);
            people.forEach(p => {
                const td = el('td');
                td.style.cssText='white-space:normal;overflow-wrap:anywhere;min-width:165px;vertical-align:top;padding-block:6px';
                let value = p[field];
                if (field === 'name') td.append(link(value,'/lightning/r/Contact/'+p.id+'/view'));
                else if (field === 'household' && p.account) td.append(link(value,'/lightning/r/Account/'+p.account+'/view'));
                else if (field === 'members' && value) td.textContent = value.length + ' — ' + value.join(', ');
                else td.textContent = value == null || value === '' ? '—' : value;
                tr.append(td);
            });
            body.append(tr);
        });
        box.append(table);
        const note = el('p',done ? 'Dismissed for the team. Restore this group to review it again.' :
            'Select a household name to view it. Review & Merge opens NPSP in a new tab. Choose the master and check field values there. Refresh groups after merging.',
            'slds-m-vertical_small');
        note.style.whiteSpace='normal';
        box.append(note);
        const actions = el('div');
        if (!done) {
            const merge = link('Review & Merge ↗', result.path);
            merge.className='slds-button slds-button_brand';
            actions.append(merge);
        }
        const choice = button(done ? 'Restore group' : 'Not a Duplicate', () => {
            if (!done && !window.confirm('Dismiss this entire group for all reviewers? No Contacts or households will be changed. You can restore it under Show dismissed.')) return;
            choice.disabled=true;
            remote(decide,[id,result.signature,!done], value => {
                if (value === null) {
                    choice.disabled=false;
                    note.textContent='Could not save the decision. Refresh the group and try again.';
                    return;
                }
                if (value) dismissed.add(id); else dismissed.delete(id);
                close(row);
                refresh();
                status.textContent += value ? ' · Group dismissed' : ' · Group restored';
            });
        });
        actions.append(choice,button('Skip for now',()=>{
            close(row);
            row.parentNode.append(row);
            refresh();
            status.textContent += ' · Moved to the end until refresh';
        }));
        box.append(actions);
    }
    function open(row) {
        if (row.detail) { close(row);refresh();return; }
        const detail = el('tr');
        const box = el('td','Loading comparison…');
        box.colSpan=5;
        box.style.cssText='background:#f3f7fb;padding:1rem;white-space:normal';
        detail.append(box);
        row.after(detail);
        row.detail=detail;
        row.querySelector('button').setAttribute('aria-expanded','true');
        refresh();
        remote(compare,[row.dataset.group],result=>{
            if (row.detail!==detail) return;
            if (!result) {
                box.textContent='This group may have changed or you may lack access. Refresh the page or open the record set.';
                return;
            }
            display(row,box,result);
            if (row.dataset.group===requested) row.scrollIntoView({block:'start'});
        });
    }
    rows.forEach(row=>{ row.querySelector('button').onclick=()=>open(row); });
    toggle.onclick=()=>{showAll=!showAll;refresh();};
    byId('refreshReview').onclick=()=>window.location.reload();
    refresh();
    if (requested) {
        const row=rows.find(r=>r.dataset.group===requested);
        if (row) {
            showAll=dismissed.has(requested);
            open(row);
        } else status.textContent='This group is no longer on this list. Check the full report.';
    }
};
