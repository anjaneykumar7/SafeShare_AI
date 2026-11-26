import 'package:detection_engine/detection_engine.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../ai/ai_models.dart';

/// Gradient rounded-square logo with a shield, as in the prototype.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF7C4DFF), Color(0xFF5B2FB0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(color: AppColors.primary.withValues(alpha: 0.28), blurRadius: size * 0.3, offset: Offset(0, size * 0.08)),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.shield_rounded, color: Colors.white, size: size * 0.66),
          Icon(Icons.shield_rounded, color: const Color(0xFFB39DFF), size: size * 0.36),
          Positioned(
            top: size * 0.32,
            child: Icon(Icons.shield_rounded, color: const Color(0xFF7C4DFF), size: size * 0.2),
          ),
        ],
      ),
    );
  }
}

class BrandTitle extends StatelessWidget {
  const BrandTitle({super.key, this.logoSize = 36, this.fontSize = 22});
  final double logoSize;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: logoSize),
        const SizedBox(width: 10),
        Text('ShareLess',
            style: context.text.titleLarge?.copyWith(fontSize: fontSize, fontWeight: FontWeight.w800)),
      ],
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
  const StatusPill({
    super.key,
    required this.label,
    required this.color,
    this.background,
    this.icon,
  });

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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 15, color: color), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: context.text.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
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
      RiskLevel.critical => const Color(0xFFB91C1C),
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
    return StatusPill(label: level.label, color: color, background: bg, icon: Icons.bar_chart_rounded);
  }
}

/// Primary call-to-action with the prototype's purple gradient.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onPressed,
    this.busy = false,
    this.height = 54,
  });

  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onPressed;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled || busy ? 1 : 0.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: AppColors.buttonGradient,
            borderRadius: BorderRadius.circular(AppRadii.button),
            boxShadow: enabled
                ? [BoxShadow(color: AppColors.primary.withValues(alpha: 0.3), blurRadius: 14, offset: const Offset(0, 6))]
                : null,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              borderRadius: BorderRadius.circular(AppRadii.button),
              child: SizedBox(
                height: height,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (busy)
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                        )
                      else if (icon != null)
                        Icon(icon, color: Colors.white, size: 22),
                      if (busy || icon != null) const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelLarge?.copyWith(color: Colors.white, fontSize: 16),
                        ),
                      ),
                      if (trailingIcon != null) ...[
                        const SizedBox(width: 10),
                        Icon(trailingIcon, color: Colors.white, size: 22),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tinted rounded square holding an icon.
class IconWell extends StatelessWidget {
  const IconWell({super.key, required this.icon, this.color, this.background, this.size = 44});
  final IconData icon;
  final Color? color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? context.palette.tint,
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: Icon(icon, color: color ?? context.colors.primary, size: size * 0.52),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(0, 20, 0, 10)});
  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(title, style: context.text.titleMedium?.copyWith(fontSize: 18, fontWeight: FontWeight.w700))),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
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
            IconWell(icon: icon, size: 72),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: context.text.titleMedium?.copyWith(fontSize: 18)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.palette.muted)),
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
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cloud ? context.palette.tint : context.palette.safeBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cloud ? context.colors.primary.withValues(alpha: 0.25) : AppColors.safe.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(cloud ? Icons.cloud_outlined : Icons.smartphone_rounded,
              color: cloud ? context.colors.primary : AppColors.safe),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Generated ${cloud ? 'in the cloud' : 'on this device'} · ${provider.label}',
                    style: context.text.labelMedium?.copyWith(color: cloud ? context.colors.primary : AppColors.safe)),
                const SizedBox(height: 2),
                Text(
                  cloud
                      ? 'Only the sanitized text you approved was sent.'
                      : 'Nothing left this device.',
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({super.key, required this.icon, required this.title, this.message, this.color, this.background, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Color? color;
  final Color? background;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background ?? context.palette.tint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleSmall?.copyWith(color: c)),
                if (message != null) ...[
                  const SizedBox(height: 3),
                  Text(message!, style: context.text.bodySmall?.copyWith(color: context.palette.title.withValues(alpha: 0.8))),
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
      SensitiveCategory.bankAccount => Icons.account_balance_outlined,
      SensitiveCategory.ifsc => Icons.account_balance_outlined,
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

Color severityColor(Severity s) => switch (s) {
      Severity.low => AppColors.info,
      Severity.medium => AppColors.warning,
      Severity.high => AppColors.risk,
      Severity.critical => const Color(0xFF991B1B),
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
