import 'package:flutter/material.dart';

import 'ocr_viewer_screen.dart';

class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final features = [
      _FeatureSpec(
        title: 'PPStructure Viewer',
        subtitle: 'Review prepared image and PDF OCR results.',
        icon: Icons.document_scanner_outlined,
        onTap: () => _open(
          context,
          const OcrViewerScreen(
            entryPoint: ViewerEntryPoint.ppstructureViewer,
            title: 'PPStructure Viewer',
          ),
        ),
      ),
      _FeatureSpec(
        title: 'Custom Viewer',
        subtitle: 'Import custom JSON with matching images.',
        icon: Icons.folder_open,
        onTap: () => _open(
          context,
          const OcrViewerScreen(
            entryPoint: ViewerEntryPoint.customViewer,
            title: 'Custom Viewer',
          ),
        ),
      ),
      _FeatureSpec(
        title: 'PPStructure Processor',
        subtitle: 'Upload image or PDF and process through the local API.',
        icon: Icons.cloud_upload_outlined,
        onTap: () => _open(
          context,
          const OcrViewerScreen(
            entryPoint: ViewerEntryPoint.processor,
            title: 'PPStructure Processor',
          ),
        ),
      ),
      const _FeatureSpec(
        title: 'Image to PDF',
        subtitle: 'Coming soon',
        icon: Icons.picture_as_pdf_outlined,
        enabled: false,
      ),
      const _FeatureSpec(
        title: 'PDF Splitter',
        subtitle: 'Coming soon',
        icon: Icons.call_split_outlined,
        enabled: false,
      ),
      const _FeatureSpec(
        title: 'PDF Merge',
        subtitle: 'Coming soon',
        icon: Icons.merge_type_outlined,
        enabled: false,
      ),
      const _FeatureSpec(
        title: 'PDF Compressor',
        subtitle: 'Coming soon',
        icon: Icons.compress_outlined,
        enabled: false,
      ),
      const _FeatureSpec(
        title: 'PDF Tools',
        subtitle: 'Coming soon',
        icon: Icons.tune_outlined,
        enabled: false,
      ),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F8),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Container(
                padding: const EdgeInsets.fromLTRB(28, 24, 28, 18),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: Color(0xFFE3E7EC))),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.grid_view_rounded,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'OCR Workspace',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Choose a workflow',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(24),
              sliver: SliverLayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.crossAxisExtent;
                  final columns = width >= 1100
                      ? 4
                      : width >= 760
                      ? 3
                      : width >= 520
                      ? 2
                      : 1;
                  return SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          _FeatureTile(feature: features[index]),
                      childCount: features.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 14,
                      childAspectRatio: columns == 1 ? 3.6 : 1.45,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _FeatureSpec {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool enabled;
  final VoidCallback? onTap;

  const _FeatureSpec({
    required this.title,
    required this.subtitle,
    required this.icon,
    this.enabled = true,
    this.onTap,
  });
}

class _FeatureTile extends StatelessWidget {
  final _FeatureSpec feature;

  const _FeatureTile({required this.feature});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = feature.enabled;

    return Material(
      color: enabled ? Colors.white : const Color(0xFFEFF3F7),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? feature.onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            border: Border.all(
              color: enabled
                  ? const Color(0xFFD8DEE6)
                  : const Color(0xFFE3E7EC),
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: enabled
                          ? theme.colorScheme.primary.withValues(alpha: 0.1)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      feature.icon,
                      color: enabled
                          ? theme.colorScheme.primary
                          : Colors.black38,
                    ),
                  ),
                  const Spacer(),
                  if (!enabled)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: const Color(0xFFD8DEE6)),
                      ),
                      child: const Text(
                        'Disabled',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.black45,
                        ),
                      ),
                    )
                  else
                    const Icon(Icons.arrow_forward, color: Colors.black45),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                feature.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: enabled ? const Color(0xFF111827) : Colors.black45,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                feature.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: enabled ? Colors.black54 : Colors.black38,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
