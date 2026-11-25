/// What kind of content an AI request would carry.
enum ContentClass {
  /// Original document bytes, OCR text or pasted source text.
  original,

  /// Sanitized text the user has not approved for cloud processing.
  sanitizedUnapproved,

  /// Sanitized text bound to an explicit, digest-matched consent record.
  sanitizedApproved,
}

/// Where inference may run.
enum ExecutionTarget { onDevice, cloud }

/// PRD §7 "AI routing" table, as code.
///
/// | Input                         | Allowed execution                                    |
/// |-------------------------------|------------------------------------------------------|
/// | Original OCR text or source   | Local-only inference; never automatic cloud fallback |
/// | Local model unavailable       | Deterministic detection and manual review            |
/// | Sanitized, unapproved payload | Local only                                           |
/// | Sanitized, approved payload   | Prefer local, optionally fall back to cloud          |
/// | Offline cloud request         | Remain local or cancel                               |
///
/// Remote configuration can never relax these rules: there is no input to
/// this function that allows original content to reach the cloud.
class RoutingPolicy {
  const RoutingPolicy();

  bool isAllowed(
    ContentClass content,
    ExecutionTarget target, {
    required bool localOnlyMode,
    required bool online,
  }) {
    if (target == ExecutionTarget.onDevice) return true;
    // Cloud:
    if (content != ContentClass.sanitizedApproved) return false;
    if (localOnlyMode) return false;
    if (!online) return false;
    return true;
  }

  /// Ordered list of targets to try for [content].
  List<ExecutionTarget> plan(
    ContentClass content, {
    required bool onDeviceAvailable,
    required bool localOnlyMode,
    required bool online,
    bool preferCloud = false,
  }) {
    final targets = <ExecutionTarget>[];
    final cloudOk =
        isAllowed(content, ExecutionTarget.cloud, localOnlyMode: localOnlyMode, online: online);
    if (preferCloud && cloudOk) targets.add(ExecutionTarget.cloud);
    if (onDeviceAvailable) targets.add(ExecutionTarget.onDevice);
    if (!preferCloud && cloudOk) targets.add(ExecutionTarget.cloud);
    return targets;
  }
}
