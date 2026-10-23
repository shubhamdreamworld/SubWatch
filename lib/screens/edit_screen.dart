import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/presets.dart';
import '../data/store.dart';
import '../l10n/strings.dart';
import '../models/subscription.dart';
import '../services/receipt_parser.dart';
import '../ui/parts.dart';
import '../ui/theme.dart';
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
    // The preview follows every keystroke.
    _name.addListener(_refresh);
    _price.addListener(_refresh);
    _plan.addListener(_refresh);
  }

  void _refresh() => setState(() {});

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
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _delete,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _picking ? _picker(context) : _formBody(context),
    );
  }

  Widget _picker(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('choose_service'), style: tt.headlineSmall),
                const SizedBox(height: 4),
                Text(
                  tp('prices_as_of', {'when': kPresetPricesAsOf}),
                  style: tt.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 14),
                // Anything not listed: a full-width row, always in reach.
                Panel(
                  key: const ValueKey('preset-other'),
                  padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                  onTap: () => _choosePreset(null),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.edit_rounded, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(t('other'), style: tt.titleSmall)),
                      Icon(Icons.chevron_right_rounded, color: scheme.outline),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          sliver: SliverGrid.count(
            crossAxisCount: 3,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.88,
            children: [
              for (final p in kPresets)
                _ServiceTile(
                  key: ValueKey('preset-${p.id}'),
                  name: p.name,
                  color: Color(p.color),
                  caption:
                      '${rupees(p.plans.first.price)} / ${t('per_${p.plans.first.cycle.wire}')}',
                  onTap: () => _choosePreset(p),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _formBody(BuildContext context) {
    final preset = presetById(_presetId);
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final labels = tt.labelLarge?.copyWith(color: scheme.onSurfaceVariant);
    final previewName = _name.text.trim().isEmpty
        ? t('name')
        : _name.text.trim();
    final previewPrice = double.tryParse(_price.text.trim());
    final color = Color(
      widget.existing?.colorValue ?? preset?.color ?? scheme.primary.toARGB32(),
    );
    return Form(
      key: _form,
      // One column, not a lazy list: every field stays mounted, so the form
      // validates all of them even when one is scrolled out of view.
      child: SingleChildScrollView(
        key: const ValueKey('form-list'),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A live card: what the row will look like once saved.
            Panel(
              padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
              child: Row(
                children: [
                  ServiceMark(name: previewName, color: color, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          previewName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.titleMedium,
                        ),
                        Text(
                          [
                            if (_plan.text.trim().isNotEmpty) _plan.text.trim(),
                            t('cycle_${_cycle.wire}'),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        previewPrice == null ? '₹ —' : rupees(previewPrice),
                        style: tt.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      DuePill(
                        text: _trial
                            ? t('trial_ends')
                            : inDaysText(
                                _anchor
                                    .difference(widget.store.today)
                                    .inDays
                                    .clamp(0, 100000),
                              ),
                        urgency: Urgency.calm,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (widget.draft != null && _isNew) ...[
              const SizedBox(height: 12),
              Panel(
                key: const ValueKey('draft-note'),
                color: scheme.secondaryContainer,
                border: false,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  children: [
                    Icon(
                      Icons.document_scanner_outlined,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('draft_title'),
                            style: tt.titleSmall?.copyWith(
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                          Text(
                            t('draft_body'),
                            style: tt.bodySmall?.copyWith(
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              key: const ValueKey('name'),
              controller: _name,
              decoration: InputDecoration(labelText: t('name')),
              textCapitalization: TextCapitalization.words,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? t('err_name') : null,
            ),
            if (preset != null && preset.plans.length > 1) ...[
              const SizedBox(height: 18),
              Text(t('plan'), style: labels),
              const SizedBox(height: 8),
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
              const SizedBox(height: 12),
              TextFormField(
                controller: _plan,
                decoration: InputDecoration(labelText: t('plan_optional')),
              ),
            ],
            const SizedBox(height: 12),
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
                    style: tt.titleMedium,
                    decoration: InputDecoration(
                      labelText: t('price'),
                      prefixText: '₹ ',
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
                    decoration: InputDecoration(labelText: t('billed')),
                    borderRadius: BorderRadius.circular(Radii.s),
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
            const SizedBox(height: 16),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                children: [
                  SwitchListTile(
                    key: const ValueKey('trial'),
                    title: Text(t('is_trial')),
                    subtitle: Text(t('is_trial_body')),
                    value: _trial,
                    onChanged: (v) => setState(() {
                      _trial = v;
                      // A trial usually ends within a month; the first charge then.
                      if (v &&
                          _anchor.isAfter(addMonths(widget.store.today, 1))) {
                        _anchor = widget.store.today.add(
                          const Duration(days: 7),
                        );
                      }
                      if (v && _remind == 0) _remind = 1;
                    }),
                  ),
                  const Divider(indent: 16, endIndent: 16),
                  ListTile(
                    key: const ValueKey('date'),
                    leading: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.event_rounded, size: 20),
                    ),
                    title: Text(t(_trial ? 'trial_end_date' : 'next_renewal')),
                    subtitle: Text(ddmmyyyy(_anchor)),
                    trailing: Icon(
                      Icons.edit_calendar_outlined,
                      color: scheme.primary,
                    ),
                    onTap: _pickDate,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(t('remind_me'), style: labels),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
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
            const SizedBox(height: 18),
            TextFormField(
              controller: _notes,
              maxLines: 2,
              decoration: InputDecoration(labelText: t('notes_optional')),
            ),
            if (!_isNew) ...[
              const SizedBox(height: 12),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: SwitchListTile(
                  key: const ValueKey('active'),
                  title: Text(t('active')),
                  subtitle: Text(t('active_body')),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
              ),
            ],
            const SizedBox(height: 28),
            FilledButton.icon(
              key: const ValueKey('save'),
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
              label: Text(t(_isNew ? 'add' : 'save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// One service in the picker grid: its mark, name and starting price.
class _ServiceTile extends StatelessWidget {
  const _ServiceTile({
    super.key,
    required this.name,
    required this.caption,
    required this.onTap,
    required this.color,
  });
  final String name;
  final String caption;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return PressScale(
      onTap: onTap,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ServiceMark(name: name, color: color, size: 46),
            const SizedBox(height: 10),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: tt.titleSmall,
            ),
            if (caption.isNotEmpty)
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
          ],
        ),
      ),
    );
  }
}
