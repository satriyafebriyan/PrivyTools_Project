import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';

enum ToolCategory { image, document }

enum ProcessingMode { local, cloudOrLocal }

/// Metadata describing a PrivyTools utility and its planned phase.
@immutable
class ToolItem {
  const ToolItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.processingMode,
    required this.route,
    required this.icon,
    required this.plannedPhase,
    required this.plannedCapabilities,
    required this.privacyNote,
  });

  final String id;
  final String title;
  final String subtitle;
  final ToolCategory category;
  final ProcessingMode processingMode;
  final String route;
  final IconData icon;
  final String plannedPhase;
  final List<String> plannedCapabilities;
  final String privacyNote;

  String get categoryLabel =>
      category == ToolCategory.image ? 'Image Tools' : 'Document Tools';

  String get processingLabel => processingMode == ProcessingMode.local
      ? AppConstants.localProcessingLabel
      : AppConstants.cloudOrLocalLabel;
}

/// Static catalog of the four planned PrivyTools utilities.
class ToolCatalog {
  const ToolCatalog._();

  static const ToolItem imageCompressor = ToolItem(
    id: 'image_compressor',
    title: 'Image Compressor',
    subtitle: 'Reduce image size locally with quality and target size controls.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.local,
    route: '/tools/compressor',
    icon: Icons.compress_rounded,
    plannedPhase: 'Phase 2 — Image Tools',
    plannedCapabilities: [
      'Select an image directly from your device',
      'Compress toward a target file size (for example, under 2 MB)',
      'Adjust compression quality before saving',
      'Compare resolution and file size before and after compression',
      'Save the compressed result locally on your device',
    ],
    privacyNote:
        'Processed completely on your device. Images are never uploaded to external servers.',
  );

  static const ToolItem imageToPdf = ToolItem(
    id: 'image_to_pdf',
    title: 'Image to PDF',
    subtitle: 'Merge one or multiple images into a single PDF file offline.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.local,
    route: '/tools/image-to-pdf',
    icon: Icons.picture_as_pdf_rounded,
    plannedPhase: 'Phase 2 — Image Tools',
    plannedCapabilities: [
      'Pick one or multiple images from your device',
      'Preview selected pages, reorder items, or remove unwanted images',
      'Combine all selected images into a single PDF document',
      'Save or share the generated PDF file',
    ],
    privacyNote:
        'Processed completely on your device. No internet connection or upload is required.',
  );

  static const ToolItem backgroundRemover = ToolItem(
    id: 'background_remover',
    title: 'Background Remover',
    subtitle: 'Remove or replace image backgrounds with color shades or custom photos.',
    category: ToolCategory.image,
    processingMode: ProcessingMode.cloudOrLocal,
    route: '/tools/background-remover',
    icon: Icons.auto_fix_high_rounded,
    plannedPhase: 'Phase 4 — Background Remover',
    plannedCapabilities: [
      'Remove human backgrounds offline on Android via Google ML Kit Selfie Segmentation',
      'Local solid-backdrop segmentation plus optional Slazzer Cloud AI (with upload consent)',
      'Compare before and after on transparent checkerboard preview',
      'Replace background with transparent, solid color (light/dark shades), or custom photo',
    ],
    privacyNote:
        'ML Kit & Local mode run 100% offline. Optional Slazzer Cloud AI requires your API key and explicit upload consent.',
  );

  static const ToolItem wordToPdf = ToolItem(
    id: 'word_to_pdf',
    title: 'Word to PDF',
    subtitle: 'Convert DOCX documents to PDF via ConvertAPI Cloud HD or offline local mode.',
    category: ToolCategory.document,
    processingMode: ProcessingMode.cloudOrLocal,
    route: '/tools/word-to-pdf',
    icon: Icons.description_rounded,
    plannedPhase: 'Phase 3 — Word to PDF',
    plannedCapabilities: [
      'Select and validate a DOCX document from your device',
      'Convert with ConvertAPI Cloud HD (preserves full Word layout) or 100% offline local mode',
      'Track conversion progress with upload consent, cancellation, and clear error feedback',
      'Save, open, or share the generated PDF document',
    ],
    privacyNote:
        'Cloud HD uses ConvertAPI (v2.convertapi.com) with explicit upload consent. Local mode runs 100% offline on your device.',
  );

  static const List<ToolItem> all = [
    imageCompressor,
    imageToPdf,
    backgroundRemover,
    wordToPdf,
  ];

  static List<ToolItem> get imageTools =>
      all.where((tool) => tool.category == ToolCategory.image).toList();

  static List<ToolItem> get documentTools =>
      all.where((tool) => tool.category == ToolCategory.document).toList();
}
