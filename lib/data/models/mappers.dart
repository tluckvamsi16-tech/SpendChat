import '../../domain/entities/credit_card.dart';
import '../../domain/entities/misc_entities.dart';
import '../../domain/entities/payment_method.dart';
import '../../domain/entities/planning.dart';
import '../../domain/entities/transaction_entry.dart';
import '../../domain/entities/txn_type.dart';
import '../database/app_database.dart';

/// Row <-> entity conversion. Kept separate so entities stay pure Dart.
abstract final class Mappers {
  // ----------------------------------------------------------- transactions
  static TransactionEntry txn(Map<String, Object?> r) => TransactionEntry(
        id: r.intOf('id'),
        type: TxnType.parse(r.strOrNull('type')),
        amountMinor: r.intOf('amount_minor'),
        categoryKey: r.str('category'),
        note: r.strOrNull('note'),
        merchant: r.strOrNull('merchant'),
        date: r.dateOf('date'),
        paymentMethod: PaymentMethod.parse(r.strOrNull('payment_method')),
        cardId: r.intOrNull('card_id'),
        source: TxnSource.parse(r.strOrNull('source')),
        recurringId: r.intOrNull('recurring_id'),
        emiId: r.intOrNull('emi_id'),
        createdAt: r.dateOf('created_at'),
        updatedAt: r.dateOf('updated_at'),
        deletedAt: r.dateOrNull('deleted_at'),
      );

  static Map<String, Object?> txnRow(TransactionEntry t) => {
        if (t.id != null) 'id': t.id,
        'type': t.type.name,
        'amount_minor': t.amountMinor,
        'category': t.categoryKey,
        'note': t.note,
        'merchant': t.merchant,
        'date': ms(t.date),
        'payment_method': t.paymentMethod.key,
        'card_id': t.cardId,
        'source': t.source.name,
        'recurring_id': t.recurringId,
        'emi_id': t.emiId,
        'created_at': ms(t.createdAt),
        'updated_at': ms(t.updatedAt),
        'deleted_at': t.deletedAt == null ? null : ms(t.deletedAt!),
      };

  // ------------------------------------------------------------------ cards
  static CreditCard card(Map<String, Object?> r) => CreditCard(
        id: r.intOf('id'),
        nickname: r.str('nickname'),
        bank: r.strOrNull('bank'),
        last4: r.strOrNull('last4'),
        creditLimitMinor: r.intOf('credit_limit_minor'),
        statementDay: r.intOf('statement_day'),
        dueDay: r.intOf('due_day'),
        openingOutstandingMinor: r.intOf('opening_outstanding_minor'),
        minimumDueMinor: r.intOrNull('minimum_due_minor'),
        archived: r.boolOf('archived'),
        createdAt: r.dateOf('created_at'),
      );

  static Map<String, Object?> cardRow(CreditCard c) => {
        if (c.id != null) 'id': c.id,
        'nickname': c.nickname,
        'bank': c.bank,
        'last4': c.last4,
        'credit_limit_minor': c.creditLimitMinor,
        'statement_day': c.statementDay,
        'due_day': c.dueDay,
        'opening_outstanding_minor': c.openingOutstandingMinor,
        'minimum_due_minor': c.minimumDueMinor,
        'archived': boolToInt(c.archived),
        'created_at': ms(c.createdAt),
      };

  // ------------------------------------------------------------------- emis
  static Emi emi(Map<String, Object?> r) => Emi(
        id: r.intOf('id'),
        name: r.str('name'),
        kind: EmiKind.parse(r.strOrNull('kind')),
        monthlyMinor: r.intOf('monthly_minor'),
        totalMonths: r.intOf('total_months'),
        remainingMonths: r.intOf('remaining_months'),
        nextDueDate: r.dateOf('next_due_date'),
        anchorDay: r.intOf('anchor_day'),
        cardId: r.intOrNull('card_id'),
        autoRecord: r.boolOf('auto_record'),
        active: r.boolOf('active'),
        createdAt: r.dateOf('created_at'),
      );

  static Map<String, Object?> emiRow(Emi e) => {
        if (e.id != null) 'id': e.id,
        'name': e.name,
        'kind': e.kind.key,
        'monthly_minor': e.monthlyMinor,
        'total_months': e.totalMonths,
        'remaining_months': e.remainingMonths,
        'next_due_date': ms(e.nextDueDate),
        'anchor_day': e.anchorDay,
        'card_id': e.cardId,
        'auto_record': boolToInt(e.autoRecord),
        'active': boolToInt(e.active),
        'created_at': ms(e.createdAt),
      };

  // -------------------------------------------------------------- recurring
  static RecurringRule recurring(Map<String, Object?> r) => RecurringRule(
        id: r.intOf('id'),
        title: r.str('title'),
        type: TxnType.parse(r.strOrNull('type')),
        amountMinor: r.intOf('amount_minor'),
        categoryKey: r.str('category'),
        paymentMethod: PaymentMethod.parse(r.strOrNull('payment_method')),
        cardId: r.intOrNull('card_id'),
        frequency: RepeatFrequency.parse(r.strOrNull('frequency')),
        nextRun: r.dateOf('next_run'),
        anchorDay: r.intOf('anchor_day'),
        autoAdd: r.boolOf('auto_add'),
        active: r.boolOf('active'),
        note: r.strOrNull('note'),
        createdAt: r.dateOf('created_at'),
      );

  static Map<String, Object?> recurringRow(RecurringRule x) => {
        if (x.id != null) 'id': x.id,
        'title': x.title,
        'type': x.type.name,
        'amount_minor': x.amountMinor,
        'category': x.categoryKey,
        'payment_method': x.paymentMethod.key,
        'card_id': x.cardId,
        'frequency': x.frequency.key,
        'next_run': ms(x.nextRun),
        'anchor_day': x.anchorDay,
        'auto_add': boolToInt(x.autoAdd),
        'active': boolToInt(x.active),
        'note': x.note,
        'created_at': ms(x.createdAt),
      };

  // ------------------------------------------------------------------ bills
  static Bill bill(Map<String, Object?> r) => Bill(
        id: r.intOf('id'),
        name: r.str('name'),
        kind: BillKind.parse(r.strOrNull('kind')),
        amountMinor: r.intOrNull('amount_minor'),
        nextDueDate: r.dateOf('next_due_date'),
        frequency: RepeatFrequency.parse(r.strOrNull('frequency')),
        anchorDay: r.intOf('anchor_day'),
        remind: r.boolOf('remind'),
        active: r.boolOf('active'),
        createdAt: r.dateOf('created_at'),
      );

  static Map<String, Object?> billRow(Bill b) => {
        if (b.id != null) 'id': b.id,
        'name': b.name,
        'kind': b.kind.key,
        'amount_minor': b.amountMinor,
        'next_due_date': ms(b.nextDueDate),
        'frequency': b.frequency.key,
        'anchor_day': b.anchorDay,
        'remind': boolToInt(b.remind),
        'active': boolToInt(b.active),
        'created_at': ms(b.createdAt),
      };

  // ---------------------------------------------------------------- budgets
  static Budget budget(Map<String, Object?> r) => Budget(
        id: r.intOf('id'),
        categoryKey: r.str('category'),
        limitMinor: r.intOf('limit_minor'),
      );

  // ------------------------------------------------------------------ goals
  static SavingsGoal goal(Map<String, Object?> r) => SavingsGoal(
        id: r.intOf('id'),
        name: r.str('name'),
        targetMinor: r.intOf('target_minor'),
        savedMinor: r.intOf('saved_minor'),
        targetDate: r.dateOrNull('target_date'),
        createdAt: r.dateOf('created_at'),
      );

  static Map<String, Object?> goalRow(SavingsGoal g) => {
        if (g.id != null) 'id': g.id,
        'name': g.name,
        'target_minor': g.targetMinor,
        'saved_minor': g.savedMinor,
        'target_date': g.targetDate == null ? null : ms(g.targetDate!),
        'created_at': ms(g.createdAt),
      };

  // ------------------------------------------------------------------ rules
  static MerchantRule rule(Map<String, Object?> r) => MerchantRule(
        id: r.intOf('id'),
        keyword: r.str('keyword'),
        categoryKey: r.str('category'),
        hits: r.intOf('hits'),
        updatedAt: r.dateOf('updated_at'),
      );

  // -------------------------------------------------------------------- sms
  static DetectedSms sms(Map<String, Object?> r) => DetectedSms(
        id: r.intOf('id'),
        hash: r.str('hash'),
        sender: r.str('sender'),
        body: r.str('body'),
        receivedAt: r.dateOf('received_at'),
        transactionDate: r.dateOf('txn_date'),
        type: TxnType.parse(r.strOrNull('type')),
        amountMinor: r.intOf('amount_minor'),
        merchant: r.strOrNull('merchant'),
        cardLast4: r.strOrNull('card_last4'),
        accountLast4: r.strOrNull('account_last4'),
        isCardTxn: r.boolOf('is_card'),
        status: DetectedStatus.parse(r.strOrNull('status')),
        transactionId: r.intOrNull('transaction_id'),
      );

  static Map<String, Object?> smsRow(DetectedSms s) => {
        if (s.id != null) 'id': s.id,
        'hash': s.hash,
        'sender': s.sender,
        'body': s.body,
        'received_at': ms(s.receivedAt),
        'txn_date': ms(s.transactionDate),
        'type': s.type.name,
        'amount_minor': s.amountMinor,
        'merchant': s.merchant,
        'card_last4': s.cardLast4,
        'account_last4': s.accountLast4,
        'is_card': boolToInt(s.isCardTxn),
        'status': s.status.name,
        'transaction_id': s.transactionId,
      };

  // ------------------------------------------------------------------- chat
  static ChatMessage chat(Map<String, Object?> r) => ChatMessage(
        id: r.intOf('id'),
        text: r.str('text'),
        transactionId: r.intOrNull('transaction_id'),
        isError: r.boolOf('is_error'),
        source: r.strOrNull('source') ?? 'chat',
        createdAt: r.dateOf('created_at'),
      );
}
