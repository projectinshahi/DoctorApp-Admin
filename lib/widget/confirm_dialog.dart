import 'package:flutter/material.dart';

import '../core/theam/theam_dart.dart';

/// One look for every "are you sure?" on the student screens.
///
/// Full access, Block / Unblock, Sign out and Delete all build on this, so the
/// four confirms read as one family: a tinted icon, a plain title, who it is
/// about, a short list of consequences and one primary action. Only the accent
/// colour and the words change.
///
/// The caller decides what confirming means through [onConfirm]; null draws the
/// primary button disabled (the delete dialog does this until the email
/// matches). Cancel always pops `false`.
class LmsConfirmDialog extends StatelessWidget {
  /// The icon in the tinted circle at the top left.
  final IconData icon;

  /// Tints the icon circle and, unless [confirmColor] is set, the button.
  final Color accent;

  final String title;

  /// Who the action is about. When [identityName] is null or the same as the
  /// email, only the email is shown.
  final String? identityName;
  final String? identityEmail;

  /// One or two sentences under the header.
  final String? lead;

  /// The consequences, one short line each.
  final List<ConfirmPoint> points;

  /// A tinted note under the points (a caution or a tip).
  final ConfirmCallout? callout;

  /// Anything else the dialog needs below the callout (the delete dialog's
  /// type-the-email field).
  final Widget? extra;

  final String cancelLabel;
  final String confirmLabel;
  final IconData? confirmIcon;
  final Color? confirmColor;
  final VoidCallback? onConfirm;

  const LmsConfirmDialog({
    super.key,
    required this.icon,
    required this.accent,
    required this.title,
    required this.confirmLabel,
    required this.onConfirm,
    this.identityName,
    this.identityEmail,
    this.lead,
    this.points = const [],
    this.callout,
    this.extra,
    this.cancelLabel = 'Cancel',
    this.confirmIcon,
    this.confirmColor,
  });

  /// Wide enough for a sentence per line, narrow enough to read as a dialog on
  /// a full-width admin browser window.
  static const maxWidth = 460.0;

  @override
  Widget build(BuildContext context) {
    final buttonColor = confirmColor ?? accent;

    return Dialog(
      backgroundColor: LmsColors.surface,
      surfaceTintColor: Colors.transparent,
      // On a phone the dialog keeps a 16px margin instead of touching the edge.
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    if (lead != null) ...[
                      const SizedBox(height: 18),
                      Text(
                        lead!,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: LmsColors.textDark,
                        ),
                      ),
                    ],
                    if (points.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      for (var i = 0; i < points.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _point(points[i]),
                      ],
                    ],
                    if (callout != null) ...[
                      const SizedBox(height: 16),
                      _callout(callout!),
                    ],
                    if (extra != null) ...[
                      const SizedBox(height: 18),
                      extra!,
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: LmsColors.border),
            Container(
              color: LmsColors.bg,
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 14),
              // Side by side, right-aligned; stacked when a phone is too
              // narrow for both.
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 10,
                overflowSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: LmsColors.textDark,
                      backgroundColor: LmsColors.surface,
                      side: const BorderSide(color: LmsColors.border),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(cancelLabel),
                  ),
                  FilledButton(
                    onPressed: onConfirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: buttonColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          buttonColor.withValues(alpha: 0.35),
                      disabledForegroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (confirmIcon != null) ...[
                          Icon(confirmIcon, size: 17),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            confirmLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 23, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                    color: LmsColors.textDark,
                  ),
                ),
              ),
              if (identityEmail != null) ...[
                const SizedBox(height: 8),
                _identity(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// Name and email in a small chip, so the title stays short and the email
  /// is still impossible to miss.
  Widget _identity() {
    final email = identityEmail!;
    final name = identityName?.trim();
    final hasName = name != null && name.isNotEmpty && name != email;
    final initialSource = hasName ? name : email;
    final initial =
        initialSource.isEmpty ? '?' : initialSource[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
      decoration: BoxDecoration(
        color: LmsColors.bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LmsColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: LmsColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              initial,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: LmsColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasName)
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: LmsColors.textDark,
                    ),
                  ),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: hasName ? 11.5 : 12.5,
                    fontWeight: hasName ? FontWeight.w400 : FontWeight.w700,
                    color: hasName ? LmsColors.textGrey : LmsColors.textDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _point(ConfirmPoint point) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(point.icon, size: 15, color: accent),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              point.text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: LmsColors.textDark,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _callout(ConfirmCallout c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(c.icon, size: 17, color: c.color),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              c.text,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: LmsColors.textDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One consequence line in an [LmsConfirmDialog].
class ConfirmPoint {
  final IconData icon;
  final String text;
  const ConfirmPoint(this.icon, this.text);
}

/// The tinted note in an [LmsConfirmDialog].
class ConfirmCallout {
  final IconData icon;
  final String text;
  final Color color;
  const ConfirmCallout({
    required this.text,
    this.icon = Icons.info_outline_rounded,
    this.color = LmsColors.primary,
  });
}
