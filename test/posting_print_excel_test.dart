// Owner, 26 Dec: full-screen travellers Print + Export Excel.
// Selected rows win, otherwise the filtered shown rows; CEO amounts
// only for the CEO, staff export carries none.
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

PostingRow _r(String id, int line) => PostingRow(
      id: id, line: line,
      fields: {'status':'issued','name':'ZZ Pax $line','ticketNumber':'157000000000$line','sector':'LHE-JED','travelDate':'2027-01-05','farePkr':90000,'taxesPkr':30000,'costPkr':120000,'salePkr':123000,'airlineRefundPkr':0,'refundToCustomerPkr':0},
      errors: const [], state:'imported', agentId:'', agentName:'',
      importedAt:'', source:'', postingRef:'', invoice:'', postedBy:'',
      postedAt:'', paidPkr:0, importStatus:'Imported', allocation:'Not Allocated',
      posting:'Not Posted', payment:'', block:'',
      reasons: const ['Agent not selected','Selling pending'],
      costVendor:'ZZ Desk');
PostingBoard _b(bool ceo, List<PostingRow> rows) => PostingBoard(
      service:'ticket',
      fields: const [
        PostingField('status','Status','text',false),
        PostingField('name','Passenger name','text',true),
        PostingField('ticketNumber','Ticket number','text',false),
        PostingField('sector','Sectors','text',false),
        PostingField('travelDate','Travel date','date',false),
        PostingField('farePkr','Fare','money',false),
        PostingField('costPkr','Cost amount','money',false),
      ],
      template: const [['Status','Passenger name','Ticket number','Sectors','Travel date'],['Issued','','','','']],
      rows: rows, agents: const [], batches: const [], services: const ['ticket'],
      canImport:true, canPost:true, ceoAmounts:ceo);

void main() {
  test('CEO export carries fare taxes cost selling margin', () {
    final t = postingExportTable(_b(true, [_r('1',1)]), [_r('1',1)]);
    expect(t.headers, containsAll(['Fare (PKR)','Taxes (PKR)','Cost (PKR)','Selling (PKR)','Margin (PKR)','Manual notes']));
    final row = t.rows.single;
    // Hand math: 90,000 + 30,000 = 120,000 cost; margin 3,000.
    expect(row[t.headers.indexOf('Cost (PKR)')], '120000');
    expect(row[t.headers.indexOf('Margin (PKR)')], '3000');
    expect(row[t.headers.indexOf('Passenger name')], 'ZZ Pax 1');
  });
  test('staff export carries no CEO amounts', () {
    final t = postingExportTable(_b(false, [_r('1',1)]), [_r('1',1)]);
    expect(t.headers.join(' '), isNot(contains('Cost')));
    expect(t.headers.join(' '), isNot(contains('Fare')));
    expect(t.rows.single.join(' '), isNot(contains('120000')));
    expect(t.headers, contains('Sale (PKR)'));
  });
}
