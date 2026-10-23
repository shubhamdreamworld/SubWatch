import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../services/receipt_parser.dart';
import '../util/format.dart';

/// Add a subscription (pick a ready-made service, or "Other") or edit one.
class EditScreen extends StatefulWidget {
  const EditScreen({
    super.key,
    required this.store,
    this.existing,
    this.startPreset,
    this.draft,
  });

  final SubscriptionStore store;
  final Subscription? existing;

  /// Opens on this service's form, past the picker (a suggestion tapped).
  final Preset? startPreset;

  /// Read from a payment screenshot: opens filled in, to be checked.
  final ReceiptGuess? draft;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _plan;
  late final TextEditingController _notes;
  late BillingCycle _cycle;
  late DateTime _anchor;
  late int _remind;
  late bool _active;
  late bool _trial;
  String? _presetId;

  /// A new subscription starts on the service picker.
  late bool _picking;

  bool get _isNew => widget.existing == null;

  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    final today = widget.store.today;
    _name = TextEditingController(text: s?.name ?? '');
    _price = TextEditingController(text: s == null ? '' : _priceText(s.price));
    _plan = TextEditingController(text: s?.plan ?? '');
    _notes = TextEditingController(text: s?.notes ?? '');
    _cycle = s?.cycle ?? BillingCycle.monthly;
    // An existing one shows its next renewal, the date the person thinks in.
    _anchor = s?.nextRenewal(today) ?? addMonths(today, 1);
    _remind = s?.remindDaysBefore ?? 3;
    _active = s?.active ?? true;
    _trial = s?.inTrial(today) ?? false;
    _presetId = s?.presetId;
    _picking = _isNew;
    if (_isNew && widget.startPreset != null) {
      _presetId = widget.startPreset!.id;
      _name.text = widget.startPreset!.name;
      _applyPlan(widget.startPreset!.plans.first);
      _picking = false;
    }
    final g = widget.draft;
    if (_isNew && g != null) {
      _picking = false;
      if (g.preset != null) {
        _presetId = g.preset!.id;
        _name.text = g.preset!.name;
        final plan =
            g.preset!.plans.where((p) => p.name == g.planName).firstOrNull ??
            g.preset!.plans.first;
        _applyPlan(plan);
      }
      if (g.planName != null) _plan.text = g.planName!;
      if (g.amount != null) _price.text = _priceText(g.amount!);
      if (g.cycle != null) _cycle = g.cycle!;
      if (g.date != null) {
        // A payment date: the renewal is one cycle on. Either way the next
        // renewal from today is shown.
        final first = g.dateIsRenewal
            ? g.date!
            : renewalAfterPayment(g.date!, _cycle);
        _anchor = Subscription(
          id: '',
          name: '',
          price: 0,
          cycle: _cycle,
          anchor: first,
        ).nextRenewal(today);
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _plan.dispose();
    _notes.dispose();
    super.dispose();
  }

  static String _priceText(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

  void _choosePreset(Preset? p) {
    setState(() {
      _picking = false;
      _presetId = p?.id;
      if (p != null) {
        _name.text = p.name;
        _applyPlan(p.plans.first);
      }
    });
  }

  void _applyPlan(PresetPlan plan) {
    _plan.text = plan.name;
    _price.text = _priceText(plan.price);
    _cycle = plan.cycle;
  }

  Future<void> _pickDate() async {
    final today = widget.store.today;
    final d = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 5),
      helpText: t(_trial ? 'trial_end_date' : 'next_renewal'),
    );
    if (d != null) setState(() => _anchor = dayOf(d));
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final price = double.parse(_price.text.trim());
    final preset = presetById(_presetId);
    final s = Subscription(
      id: widget.existing?.id ?? widget.store.newId(),
      name: _name.text.trim(),
      price: price,
      cycle: _cycle,
      // A trial: the first charge is the trial's last day.
      anchor: _anchor,
      plan: _plan.text.trim(),
      presetId: _presetId,
      remindDaysBefore: _remind,
      notes: _notes.text.trim(),
      active: _active,
      colorValue: widget.existing?.colorValue ?? preset?.color,
      trialEndsOn: _trial ? _anchor : null,
      source:
          widget.existing?.source ??
          (widget.draft != null ? SubSource.screenshot : SubSource.manual),
    );
    await widget.store.upsert(s);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tp('delete_title', {'name': widget.existing!.name})),
        content: Text(t('delete_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('keep')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('delete')),
          ),
        ],
      ),
    );
    if (yes == true) {
      await widget.store.remove(widget.existing!.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t(_isNew ? 'add_subscription' : 'edit_subscription')),
        actions: [
          if (!_isNew)
            IconButton(
              key: const ValueKey('delete'),
              tooltip: t('delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
        ],
      ),
      body: _picking ? _picker(context) : _formBody(context),
    );
  }

  Widget _picker(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          t('choose_service'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          tp('prices_as_of', {'when': kPresetPricesAsOf}),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final p in kPresets)
              ActionChip(
                key: ValueKey('preset-${p.id}'),
                avatar: CircleAvatar(
                  backgroundColor: Color(p.color),
                  radius: 8,
                ),
                label: Text(p.name),
                onPressed: () => _choosePreset(p),
              ),
            ActionChip(
              key: const ValueKey('preset-other'),
              avatar: const Icon(Icons.edit_outlined, size: 18),
              label: Text(t('other')),
              onPressed: () => _choosePreset(null),
            ),
          ],
        ),
      ],
    );
  }

  Widget _formBody(BuildContext context) {
    final preset = presetById(_presetId);
    final labels = Theme.of(context).textTheme.labelLarge;
    return Form(
      key: _form,
      child: ListView(
        key: const ValueKey('form-list'),
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.draft != null && _isNew) ...[
            Card(
              key: const ValueKey('draft-note'),
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                leading: const Icon(Icons.document_scanner_outlined),
                title: Text(t('draft_title')),
                subtitle: Text(t('draft_body')),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextFormField(
            key: const ValueKey('name'),
            controller: _name,
            decoration: InputDecoration(
              labelText: t('name'),
              border: const OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? t('err_name') : null,
          ),
          if (preset != null && preset.plans.length > 1) ...[
            const SizedBox(height: 16),
            Text(t('plan'), style: labels),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pl in preset.plans)
                  ChoiceChip(
                    key: ValueKey('plan-${pl.name}'),
                    label: Text('${pl.name} · ${rupees(pl.price)}'),
                    selected: _plan.text == pl.name,
                    onSelected: (_) => setState(() => _applyPlan(pl)),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 16),
            TextFormField(
              controller: _plan,
              decoration: InputDecoration(
                labelText: t('plan_optional'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  key: const ValueKey('price'),
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: InputDecoration(
                    labelText: t('price'),
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                  ),
                  validator: (v) {
                    final p = double.tryParse((v ?? '').trim());
                    if (p == null) return t('err_price');
                    if (p <= 0 || p > 1000000) return t('err_price_check');
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<BillingCycle>(
                  key: const ValueKey('cycle'),
                  initialValue: _cycle,
                  decoration: InputDecoration(
                    labelText: t('billed'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final c in BillingCycle.values)
                      DropdownMenuItem(
                        value: c,
                        child: Text(t('cycle_${c.wire}')),
                      ),
                  ],
                  onChanged: (c) => setState(() => _cycle = c ?? _cycle),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const ValueKey('trial'),
            contentPadding: EdgeInsets.zero,
            title: Text(t('is_trial')),
            subtitle: Text(t('is_trial_body')),
            value: _trial,
            onChanged: (v) => setState(() {
              _trial = v;
              // A trial usually ends within a month; the first charge then.
              if (v && _anchor.isAfter(addMonths(widget.store.today, 1))) {
                _anchor = widget.store.today.add(const Duration(days: 7));
              }
              if (v && _remind == 0) _remind = 1;
            }),
          ),
          ListTile(
            key: const ValueKey('date'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_outlined),
            title: Text(t(_trial ? 'trial_end_date' : 'next_renewal')),
            subtitle: Text(ddmmyyyy(_anchor)),
            trailing: const Icon(Icons.edit_calendar_outlined),
            onTap: _pickDate,
          ),
          const SizedBox(height: 8),
          Text(t('remind_me'), style: labels),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final d in const [0, 1, 3, 7])
                ChoiceChip(
                  key: ValueKey('remind-$d'),
                  label: Text(
                    d == 0
                        ? t('remind_never')
                        : (d == 1
                              ? t('remind_1')
                              : tp('remind_n', {'n': '$d'})),
                  ),
                  selected: _remind == d,
                  onSelected: (_) => setState(() => _remind = d),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _notes,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: t('notes_optional'),
              border: const OutlineInputBorder(),
            ),
          ),
          if (!_isNew)
            SwitchListTile(
              key: const ValueKey('active'),
              contentPadding: EdgeInsets.zero,
              title: Text(t('active')),
              subtitle: Text(t('active_body')),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const ValueKey('save'),
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(t(_isNew ? 'add' : 'save')),
          ),
        ],
      ),
    );
  }
}
