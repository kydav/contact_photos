import 'dart:async';
import 'dart:math' as math;

import 'package:contact_photos/models/company_search_result.dart';
import 'package:contact_photos/screens/company_query/edit_company_name_dialog.dart';
import 'package:contact_photos/screens/company_query/manual_company_dialog.dart';
import 'package:contact_photos/services/analytics_service.dart';
import 'package:contact_photos/services/hybrid_company_search_service.dart';
import 'package:contact_photos/ui/app_text_field.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef CompanySelectedCallback = void Function(CompanySearchResult company);

class CompanyQueryWidget extends HookWidget {
  const CompanyQueryWidget({
    required this.onCompanySelected,
    super.key,
  });

  final CompanySelectedCallback onCompanySelected;

  @override
  Widget build(BuildContext context) {
    final queryController = useTextEditingController();
    final isLoading = useState(false);
    final hasSearched = useState(false);
    final errorText = useState<String?>(null);
    final companies = useState<List<CompanySearchResult>>([]);

    Future<void> searchCompanies() async {
      final query = queryController.text.trim();
      if (query.isEmpty) {
        errorText.value = 'Enter a company name to search.';
        companies.value = [];
        return;
      }

      unawaited(AnalyticsService.searchPageSearched(name: query));
      isLoading.value = true;
      hasSearched.value = true;
      errorText.value = null;

      try {
        companies.value = await HybridCompanySearchService.searchCompanies(
          query,
        );
      } catch (error) {
        errorText.value = 'Could not search companies: $error';
        companies.value = [];
      } finally {
        isLoading.value = false;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          const SizedBox(
            height: 20,
          ),
          Row(children: [
            Expanded(
              child: AppTextField(
                controller: queryController,
                placeholder: 'Search',
                prefixIcon: Icons.search,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.search,
                autofocus: true,
                onSubmitted: (_) => searchCompanies(),
                textStyle:
                    TextStyle(color: Theme.of(context).colorScheme.onSurface),
                placeholderStyle:
                    TextStyle(color: Theme.of(context).colorScheme.onSurface),
              ),
            ),
          ]),
          if (isLoading.value) ...[
            const Center(child: GlassProgressIndicator.linear())
          ],
          if (errorText.value != null) ...[
            Text(
              errorText.value!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (hasSearched.value &&
              companies.value.isEmpty &&
              !isLoading.value) ...[
            const Text('No companies matched your query.'),
          ],
          if (companies.value.isNotEmpty) ...[
            const SizedBox(height: 4),
            Expanded(
              child: SingleChildScrollView(
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: companies.value.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final company = companies.value[index];
                    void selectCompany() {
                      unawaited(
                        AnalyticsService.searchPageSelectedCompanyResult(
                          name: company.name,
                          url: company.websiteUrl,
                        ),
                      );
                      onCompanySelected(company);
                    }

                    return GlassCard(
                      shape: const LiquidRoundedRectangle(borderRadius: 20),
                      child: ListTile(
                        onTap: selectCompany,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 1, vertical: 2),
                        title: Text(company.name),
                        subtitle: Text(company.websiteUrl),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 10,
                          children: [
                            GlassButton(
                              icon: Icon(Icons.edit,
                                  color:
                                      Theme.of(context).colorScheme.onSurface),
                              label: 'Edit',
                              height: 50,
                              width: 50,
                              settings: LiquidGlassSettings(
                                thickness: 5,
                                ambientStrength: 0.5,
                                lightIntensity: 0.8,
                                lightAngle: 0.75 * math.pi,
                                glassColor: Colors.blue.withValues(alpha: 0.1),
                              ),
                              onTap: () async {
                                final newCompany =
                                    await showDialog<CompanySearchResult>(
                                  context: context,
                                  builder: (context) {
                                    return EditCompanyNameDialog(
                                      companySearchResult: company,
                                    );
                                  },
                                );

                                // A new list, so the edit shows: changing an
                                // item in place doesn't rebuild.
                                if (newCompany != null) {
                                  companies.value = [
                                    for (final (i, c)
                                        in companies.value.indexed)
                                      i == index ? newCompany : c,
                                  ];
                                }
                              },
                            ),
                            GlassButton(
                              icon: Icon(Icons.check,
                                  color:
                                      Theme.of(context).colorScheme.onSurface),
                              label: 'Done',
                              height: 50,
                              width: 50,
                              settings: LiquidGlassSettings(
                                thickness: 5,
                                ambientStrength: 0.5,
                                lightIntensity: 0.8,
                                lightAngle: 0.75 * math.pi,
                                glassColor: Colors.blue.withValues(alpha: 0.1),
                              ),
                              onTap: selectCompany,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
          if (hasSearched.value && !isLoading.value) ...[
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10.0, vertical: 20),
              child: GlassButton.custom(
                height: 56,
                onTap: () async {
                  unawaited(AnalyticsService
                      .searchPageEnteredManualUrlButtonTapped());
                  final selected =
                      await showModalBottomSheet<CompanySearchResult>(
                    context: context,
                    backgroundColor: Colors.transparent,
                    isScrollControlled: true,
                    builder: (sheetContext) {
                      return const ManualCompanyDialog();
                    },
                  );

                  if (selected != null) {
                    unawaited(
                        AnalyticsService.searchPageEnteredManualUrlDialogSaved(
                            url: selected.websiteUrl));
                    onCompanySelected(selected);
                  } else {
                    unawaited(AnalyticsService
                        .searchPageEnteredManualUrlDialogClosed());
                  }
                },
                shape: const LiquidRoundedRectangle(borderRadius: 40),
                child: const Text('Enter Company URL Manually'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
