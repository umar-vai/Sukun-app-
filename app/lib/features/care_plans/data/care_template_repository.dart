import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sukun_life/features/care_plans/domain/official_prescription_template_catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The template list for the bulk picker and whether it can be edited.
final class CareTemplateCatalog {
  const CareTemplateCatalog({
    required this.templates,
    required this.editable,
    this.managedByCrm = false,
  });

  /// The built-in copy, used offline or before the table is reachable.
  static const builtIn = CareTemplateCatalog(
    templates: officialPrescriptionTemplates,
    editable: false,
  );

  /// Includes inactive ones; the picker hides those.
  final List<OfficialPrescriptionTemplate> templates;

  /// True only when the list came from the database and the app is still
  /// the template master.
  final bool editable;

  /// True after the cutover: raqis edit templates in the CRM and the app
  /// shows them read-only (owner decision 2026-12-14).
  final bool managedByCrm;
}

abstract interface class CareTemplateRepository {
  /// Never throws: falls back to [CareTemplateCatalog.builtIn].
  Future<CareTemplateCatalog> load();

  /// Creates (empty id) or updates one template. Super Admin only, audited.
  Future<OfficialPrescriptionTemplate> save(
    OfficialPrescriptionTemplate template,
  );
}

final class SupabaseCareTemplateRepository implements CareTemplateRepository {
  const SupabaseCareTemplateRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<CareTemplateCatalog> load() async {
    try {
      final rows = await _client
          .from('care_templates')
          .select()
          .order('sort_order', ascending: true)
          .order('id');
      final templates = [
        for (final row in rows) OfficialPrescriptionTemplate.fromJson(row),
      ];
      if (templates.isEmpty) return CareTemplateCatalog.builtIn;
      final managedByCrm = await _managedByCrm();
      return CareTemplateCatalog(
        templates: List.unmodifiable(templates),
        editable: !managedByCrm,
        managedByCrm: managedByCrm,
      );
    } catch (_) {
      return CareTemplateCatalog.builtIn;
    }
  }

  /// The server also refuses writes while the CRM is master; this only keeps
  /// the editor from offering a save that would fail. A database without the
  /// function (older deployment) means the app is still master.
  Future<bool> _managedByCrm() async {
    try {
      final value = await _client.rpc('care_templates_managed_by_crm');
      return value == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<OfficialPrescriptionTemplate> save(
    OfficialPrescriptionTemplate template,
  ) async {
    final row = await _client.rpc(
      'admin_save_care_template',
      params: {'p_template': template.toSaveJson()},
    );
    return OfficialPrescriptionTemplate.fromJson(
      Map<String, dynamic>.from(row as Map),
    );
  }
}

final careTemplateRepositoryProvider = Provider<CareTemplateRepository>(
  (ref) => SupabaseCareTemplateRepository(Supabase.instance.client),
);
