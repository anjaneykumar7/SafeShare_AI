import 'package:detection_engine/detection_engine.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../ai/ai_models.dart';
import 'motion.dart';
import '../platform/device_words.dart';

/// Logo mark: a page with one line blacked out and one highlighted.
///
/// With [progress] the three lines are drawn in one after another (splash).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44, this.progress});
  final double size;
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LogoPainter(
        page: context.colors.primary,
        line: context.colors.onPrimary,
        marker: AppColors.marker,
        progress: progress,
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter({required this.page, required this.line, required this.marker, this.progress})
    : super(repaint: progress);
  final Color page;
  final Color line;
  final Color marker;
  final Animation<double>? progress;

  double _bar(int i) {
    final t = progress?.value ?? 1;
    final a = 0.25 + i * 0.18;
    return Curves.easeOutCubic.transform(((t - a) / 0.3).clamp(0.0, 1.0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * 0.22));
    canvas.drawRRect(r, Paint()..color = page);
    final x = s * 0.22;
    final h = s * 0.12;
    RRect bar(double top, double width) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, top, width, h), Radius.circular(h * 0.2));
    final w0 = _bar(0), w1 = _bar(1), w2 = _bar(2);
    if (w0 > 0) canvas.drawRRect(bar(s * 0.25, s * 0.56 * w0), Paint()..color = line);
    if (w1 > 0) canvas.drawRRect(bar(s * 0.44, s * 0.56 * w1), Paint()..color = marker);
    if (w2 > 0) canvas.drawRRect(bar(s * 0.63, s * 0.36 * w2), Paint()..color = line);
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.page != page || old.line != line || old.marker != marker || old.progress != progress;
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.logoSize = 26, this.fontSize = 19});
  final double logoSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: logoSize),
        const SizedBox(width: 10),
        Text(
          'ShareLess',
          style: context.text.titleLarge?.copyWith(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}

/// Text on a highlighter stroke, the way the app marks what it found.
/// The stroke is drawn left to right when the text first appears.
class MarkerText extends StatelessWidget {
  const MarkerText(this.text, {super.key, this.style, this.animate = true});
  final String text;
  final TextStyle? style;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final still = !animate || reduceMotion(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: still ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: const Interval(0.25, 1, curve: Curves.easeOutCubic),
      builder: (context, t, child) => Stack(
        children: [
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: t,
              child: DecoratedBox(
                decoration: BoxDecoration(color: context.palette.marker, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
          child!,
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text, style: (style ?? context.text.titleSmall)?.copyWith(color: AppColors.ink)),
      ),
    );
  }
}

/// A row of text tabs with an underline under the selected one.
class TextTabs<T> extends StatelessWidget {
  const TextTabs({super.key, required this.items, required this.selected, required this.onSelected});
  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: context.palette.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (value, label) in items)
              Semantics(
                button: true,
                selected: value == selected,
                child: InkWell(
                  onTap: () => onSelected(value),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: IntrinsicWidth(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            child: AnimatedDefaultTextStyle(
                              duration: Motion.fast,
                              style: context.text.labelLarge!.copyWith(
                                fontSize: 14,
                                color: value == selected ? context.colors.primary : context.palette.muted,
                                fontWeight: value == selected ? FontWeight.w700 : FontWeight.w500,
                              ),
                              child: Text(label),
                            ),
                          ),
                          AnimatedScale(
                            scale: value == selected ? 1 : 0,
                            duration: Motion.medium,
                            curve: Motion.ease,
                            child: Container(height: 2, color: context.colors.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Card with the design-system radius and border.
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.card);
    return Material(
      color: color ?? context.palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: borderColor ?? context.palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Small rounded label, e.g. "Active", "On consent", "Safe".
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color, this.background, this.icon});

  final String label;
  final Color color;
  final Color? background;
  final IconData? icon;

  factory StatusPill.safe(BuildContext context, String label, {IconData icon = Icons.verified_user_outlined}) =>
      StatusPill(label: label, color: AppColors.safe, background: context.palette.safeBg, icon: icon);

  factory StatusPill.risk(BuildContext context, String label, {IconData icon = Icons.warning_amber_rounded}) =>
      StatusPill(label: label, color: AppColors.risk, background: context.palette.riskBg, icon: icon);

  factory StatusPill.info(BuildContext context, String label, {IconData? icon}) =>
      StatusPill(label: label, color: context.colors.primary, background: context.palette.tint, icon: icon);

  factory StatusPill.warn(BuildContext context, String label, {IconData icon = Icons.info_outline}) =>
      StatusPill(label: label, color: AppColors.warning, background: context.palette.warningBg, icon: icon);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: context.palette.title, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

Color riskColor(RiskLevel level) => switch (level) {
  RiskLevel.none => AppColors.safe,
  RiskLevel.low => AppColors.safe,
  RiskLevel.moderate => AppColors.warning,
  RiskLevel.high => AppColors.risk,
  RiskLevel.critical => AppColors.risk,
};

class RiskBadge extends StatelessWidget {
  const RiskBadge({super.key, required this.level});
  final RiskLevel level;

  @override
  Widget build(BuildContext context) {
    final color = riskColor(level);
    final bg = switch (level) {
      RiskLevel.none || RiskLevel.low => context.palette.safeBg,
      RiskLevel.moderate => context.palette.warningBg,
      _ => context.palette.riskBg,
    };
    return StatusPill(label: level.label, color: color, background: bg);
  }
}

/// Primary call-to-action: a solid, flat button.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onPressed,
    this.busy = false,
    this.height = 50,
    this.expand = false,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onPressed;
  final bool busy;
  final double height;

  /// Fill the available width even inside a non-stretching parent.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return PressScale(
      enabled: enabled,
      child: SizedBox(
        height: height,
        width: expand ? double.infinity : null,
        child: FilledButton(
          onPressed: enabled ? onPressed : (busy ? () {} : null),
          style: FilledButton.styleFrom(
            backgroundColor: context.colors.primary,
            foregroundColor: context.colors.onPrimary,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.button)),
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: context.colors.onPrimary),
                )
              else if (icon != null)
                Icon(icon, size: 20),
              if (busy || icon != null) const SizedBox(width: 8),
              Flexible(
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(a),
                      child: child,
                    ),
                  ),
                  child: Text(
                    label,
                    key: ValueKey(label),
                    overflow: TextOverflow.ellipsis,
                    style: context.text.labelLarge?.copyWith(color: context.colors.onPrimary),
                  ),
                ),
              ),
              if (trailingIcon != null) ...[const SizedBox(width: 8), Icon(trailingIcon, size: 20)],
            ],
          ),
        ),
      ),
    );
  }
}

/// A fixed-size slot holding an icon (kept plain on purpose).
class IconWell extends StatelessWidget {
  const IconWell({super.key, required this.icon, this.color, this.background, this.size = 44});
  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Icon(icon, color: color ?? context.palette.title, size: size * 0.55),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(0, 24, 0, 8)});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: context.text.titleSmall?.copyWith(fontSize: 15, fontWeight: FontWeight.w700)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, this.icon, this.art, required this.title, required this.message, this.action});

  final IconData? icon;

  /// A drawing shown instead of [icon].
  final Widget? art;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (art != null)
              Entrance(child: art!)
            else if (icon != null)
              Icon(icon, size: 36, color: context.palette.muted),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: context.text.titleMedium?.copyWith(fontSize: 18)),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Shows which provider actually produced a result.
class ProviderBadge extends StatelessWidget {
  const ProviderBadge({super.key, required this.provider});
  final AiProviderKind provider;

  @override
  Widget build(BuildContext context) {
    final cloud = provider.mode == AiMode.cloud;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          cloud ? Icons.cloud_outlined : (kIsWeb ? Icons.computer_outlined : Icons.smartphone_outlined),
          size: 18,
          color: context.palette.muted,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            cloud
                ? 'Made by ${provider.label} from the redacted text you approved.'
                : 'Made on this ${Here.device} by ${provider.label}. Nothing was uploaded.',
            style: context.text.bodySmall,
          ),
        ),
      ],
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.color,
    this.background,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Color? color;
  final Color? background;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.palette.muted;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.card,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: background == null ? context.palette.border : c.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall),
                if (message != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    message!,
                    style: context.text.bodySmall?.copyWith(color: context.palette.title.withValues(alpha: 0.8)),
                  ),
                ],
                if (action != null) ...[const SizedBox(height: 8), action!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

IconData groupIcon(CategoryGroup g) => switch (g) {
  CategoryGroup.personal => Icons.person_outline_rounded,
  CategoryGroup.identity => Icons.badge_outlined,
  CategoryGroup.financial => Icons.account_balance_wallet_outlined,
  CategoryGroup.credentials => Icons.key_rounded,
  CategoryGroup.technical => Icons.lan_outlined,
  CategoryGroup.medicalLegal => Icons.local_hospital_outlined,
};

IconData categoryIcon(SensitiveCategory c) => switch (c) {
  SensitiveCategory.personalName => Icons.person_outline_rounded,
  SensitiveCategory.dateOfBirth => Icons.cake_outlined,
  SensitiveCategory.address => Icons.home_outlined,
  SensitiveCategory.phone => Icons.phone_outlined,
  SensitiveCategory.email => Icons.mail_outline_rounded,
  SensitiveCategory.aadhaar => Icons.fingerprint_rounded,
  SensitiveCategory.pan => Icons.badge_outlined,
  SensitiveCategory.passport => Icons.flight_takeoff_rounded,
  SensitiveCategory.drivingLicence => Icons.directions_car_outlined,
  SensitiveCategory.voterId => Icons.how_to_vote_outlined,
  SensitiveCategory.abha => Icons.health_and_safety_outlined,
  SensitiveCategory.nationalId => Icons.assignment_ind_outlined,
  SensitiveCategory.taxId => Icons.receipt_long_outlined,
  SensitiveCategory.visaPermit => Icons.travel_explore_rounded,
  SensitiveCategory.rationCard => Icons.featured_play_list_outlined,
  SensitiveCategory.employmentId => Icons.work_outline_rounded,
  SensitiveCategory.vehicleNumber => Icons.directions_car_filled_outlined,
  SensitiveCategory.bankAccount => Icons.account_balance_outlined,
  SensitiveCategory.ifsc => Icons.account_balance_outlined,
  SensitiveCategory.routingCode => Icons.swap_horiz_rounded,
  SensitiveCategory.card => Icons.credit_card_rounded,
  SensitiveCategory.upi => Icons.currency_rupee_rounded,
  SensitiveCategory.apiKey => Icons.key_rounded,
  SensitiveCategory.jwt => Icons.token_outlined,
  SensitiveCategory.password => Icons.password_rounded,
  SensitiveCategory.privateKey => Icons.vpn_key_outlined,
  SensitiveCategory.connectionString => Icons.storage_rounded,
  SensitiveCategory.privateUrl => Icons.link_rounded,
  SensitiveCategory.ipAddress => Icons.lan_outlined,
  SensitiveCategory.gps => Icons.location_on_outlined,
  SensitiveCategory.patientId => Icons.local_hospital_outlined,
  SensitiveCategory.legalCaseId => Icons.gavel_rounded,
  SensitiveCategory.facePhoto => Icons.account_box_outlined,
  SensitiveCategory.machineCode => Icons.qr_code_2_rounded,
};

IconData documentTypeIcon(DocumentType type) => switch (type) {
  DocumentType.aadhaarCard => Icons.fingerprint_rounded,
  DocumentType.panCard => Icons.badge_outlined,
  DocumentType.passport => Icons.flight_takeoff_rounded,
  DocumentType.drivingLicence => Icons.directions_car_outlined,
  DocumentType.voterId => Icons.how_to_vote_outlined,
  DocumentType.abhaCard => Icons.health_and_safety_outlined,
  DocumentType.nationalIdCard => Icons.assignment_ind_outlined,
  DocumentType.visaPermit => Icons.travel_explore_rounded,
  DocumentType.rationCard => Icons.featured_play_list_outlined,
  DocumentType.vehicleRc => Icons.directions_car_filled_outlined,
  DocumentType.taxReturn => Icons.account_balance_outlined,
  DocumentType.salarySlip => Icons.work_outline_rounded,
  DocumentType.bankStatement => Icons.account_balance_wallet_outlined,
  DocumentType.invoice => Icons.receipt_long_outlined,
  DocumentType.receipt => Icons.receipt_outlined,
  DocumentType.utilityBill => Icons.bolt_outlined,
  DocumentType.insurancePolicy => Icons.shield_outlined,
  DocumentType.medicalRecord => Icons.local_hospital_outlined,
  DocumentType.legalDocument => Icons.gavel_rounded,
  DocumentType.boardingPass => Icons.airplane_ticket_outlined,
  DocumentType.educationCertificate => Icons.school_outlined,
  DocumentType.developerLog => Icons.code_rounded,
  DocumentType.email => Icons.mail_outline_rounded,
  DocumentType.chat => Icons.chat_bubble_outline_rounded,
  DocumentType.general => Icons.description_outlined,
};

Color severityColor(Severity s) => switch (s) {
  Severity.low => AppColors.lightMuted,
  Severity.medium => AppColors.warning,
  Severity.high => AppColors.risk,
  Severity.critical => AppColors.risk,
};

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A titled group of rows on one card, with hairlines between rows.
class GroupCard extends StatelessWidget {
  const GroupCard({super.key, this.title, required this.children, this.dividerIndent = 16});
  final String? title;
  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadii.card);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
            child: Text(title!, style: context.text.labelMedium?.copyWith(color: context.palette.muted)),
          ),
        Material(
          color: context.palette.card,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: context.palette.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[if (i > 0) Divider(indent: dividerIndent), children[i]],
            ],
          ),
        ),
      ],
    );
  }
}

/// How an icon tile looks: marker for "found", ink for "blacked out".
enum TileTone { plain, found, redacted }

/// A rounded square holding an icon, used at the start of list rows.
class IconTile extends StatelessWidget {
  const IconTile({super.key, required this.icon, this.tone = TileTone.plain, this.size = 38});
  final IconData icon;
  final TileTone tone;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      TileTone.plain => (context.palette.tint, context.palette.title),
      TileTone.found => (context.palette.marker, AppColors.ink),
      TileTone.redacted => (context.isDark ? Colors.black : AppColors.ink, AppColors.paper),
    };
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: tone == TileTone.redacted && context.isDark ? Border.all(color: context.palette.border) : null,
      ),
      child: Icon(icon, size: size * 0.5, color: fg),
    );
  }
}

/// A list row for a file or event: icon tile, name, one short line, and a
/// trailing time or value.
class DocRow extends StatelessWidget {
  const DocRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleColor,
    this.trailing,
    this.tone = TileTone.plain,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? subtitleColor;
  final String? trailing;
  final TileTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(
          children: [
            IconTile(icon: icon, tone: tone),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodySmall?.copyWith(color: subtitleColor),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 10), Text(trailing!, style: context.text.bodySmall)],
          ],
        ),
      ),
    );
  }
}

/// A row in a settings card: a name on the left, its value on the right.
class SettingRow extends StatelessWidget {
  const SettingRow({super.key, required this.title, this.value, this.onTap, this.trailing, this.color});

  final String title;
  final String? value;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 6, onTap != null ? 10 : 16, 6),
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Expanded(
                  child: Text(title, style: context.text.bodyMedium?.copyWith(color: color)),
                ),
                if (value != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.45),
                    child: Text(
                      value!,
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium?.copyWith(color: context.palette.muted),
                    ),
                  ),
                ],
                ?trailing,
                if (onTap != null) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right, size: 22, color: context.palette.muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A settings switch row that fits inside a [GroupCard].
class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, required this.value, required this.onChanged});
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 10, 4),
            child: Row(
              children: [
                Expanded(child: Text(title, style: context.text.bodyMedium)),
                const SizedBox(width: 8),
                Switch(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A segmented choice with a thumb that slides to the selected option.
class SlidingChoice<T> extends StatelessWidget {
  const SlidingChoice({super.key, required this.items, required this.selected, required this.onSelected});
  final List<(T, String)> items;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final index = items.indexWhere((e) => e.$1 == selected).clamp(0, items.length - 1);
    final n = items.length;
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: context.palette.tint, borderRadius: BorderRadius.circular(10)),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: Motion.medium,
            curve: Motion.ease,
            alignment: Alignment(n == 1 ? 0 : -1 + 2 * index / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: context.colors.primary, borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelected(items[i].$1),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: Motion.fast,
                          style: context.text.labelLarge!.copyWith(
                            fontSize: 14,
                            color: i == index ? context.colors.onPrimary : context.palette.muted,
                          ),
                          child: Text(items[i].$2),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
