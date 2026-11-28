import 'package:flutter/material.dart';

import '../core/theam/theam_dart.dart';
import '../models/admin_student_model.dart';
import '../services/admin_student_service.dart';

/// Blocking and signing out, shared by the student list and the detail screen.
///
/// Both live here rather than on each screen because the two actions are easy
/// to confuse and the difference is carried entirely by their wording and
/// styling. Two copies would drift, and the copy that drifted would be the one
/// telling an admin that signing a student out is a punishment.
///
///   Block            a punishment. Destructive styling, names the student,
///                    revokes every session and refuses their next login.
///   Sign out         help. Plain styling, light confirm. This is the fix for
///                    a student locked out by the single-device rule after
///                    losing a phone - they sign straight back in.
///   Full access      the owner override. Confirm explains it unlocks all
///                    premium content without a plan.
///   Delete           permanent. The admin must type the student's email.

const _blockedColor = Color(0xFFB42318);
const _unverifiedColor = Color(0xFFFF9F43);

Color statusColor(AdminStudentModel student) {
  switch (student.statusValue) {
    case StudentStatus.verified:
      return LmsColors.success;
    case StudentStatus.blocked:
      return _blockedColor;
    case StudentStatus.unverified:
      return _unverifiedColor;
    case null:
      return LmsColors.textGrey;
  }
}

IconData statusIcon(AdminStudentModel student) {
  switch (student.statusValue) {
    case StudentStatus.verified:
      return Icons.check_circle_rounded;
    case StudentStatus.blocked:
      return Icons.block_rounded;
    case StudentStatus.unverified:
      return Icons.mark_email_unread_outlined;
    case null:
      return Icons.help_outline_rounded;
  }
}

/// Active · Blocked · Unverified, in one place so a row and a header can never
/// disagree about what a status looks like.
class StudentStatusChip extends StatelessWidget {
  final AdminStudentModel student;

  /// Row-sized. The header wants the larger form.
  final bool dense;

  const StudentStatusChip({
    super.key,
    required this.student,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = statusColor(student);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 10 : 12,
        vertical: dense ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcon(student), size: dense ? 12 : 14, color: color),
          SizedBox(width: dense ? 6 : 7),
          Text(
            student.statusLabel,
            style: TextStyle(
              fontSize: dense ? 11.5 : 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

void _toast(BuildContext context, String message, {bool isError = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: isError ? _blockedColor : null,
  ));
}

/// "1 device" / "3 devices" / the honest wording for none.
String _devices(int count) =>
    count == 1 ? '1 device' : '$count devices';

/// Blocks or unblocks, after a confirm that names the student.
///
/// Returns [student] carrying the status the SERVER now reports, or null if
/// nothing changed. The status is read from the response, never flipped
/// locally - the response is the only thing that knows the change landed.
/// Every other field (course, phone, createdAt, fullAccess) is kept from
/// [student], because the status reply does not carry them.
Future<AdminStudentModel?> confirmSetBlocked(
  BuildContext context,
  AdminStudentModel student, {
  required bool blocked,
}) async {
  final name = student.name?.trim().isNotEmpty == true
      ? student.name!.trim()
      : student.email;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(blocked ? 'Block $name?' : 'Unblock $name?'),
      content: Text(
        blocked
            ? 'They are signed out of every device immediately and cannot '
                'sign in again until you unblock them.\n\n'
                'If they are only locked out after losing a phone, close this '
                'and use "Sign out all devices" instead.'
            : 'They can sign in again straight away.\n\n'
                'Their old session is not restored — blocking invalidated it, '
                'so they will log in fresh.',
        style: const TextStyle(fontSize: 13.5, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(
            backgroundColor: blocked ? _blockedColor : LmsColors.primary,
          ),
          child: Text(blocked ? 'Block' : 'Unblock'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return null;

  try {
    final result = await AdminStudentService().setStatus(
      studentId: student.id,
      // Never "inactive" or "disabled" - the API takes exactly these three.
      status: blocked ? StudentStatus.blocked : StudentStatus.verified,
    );
    final updated = student.withStatusFrom(result.student);
    if (!context.mounted) return updated;

    _toast(
      context,
      blocked
          // The count is how an admin sees the block took effect rather than
          // trusting that it did. Zero is normal, not a failure.
          ? (result.sessionsRevoked == 0
              ? 'Blocked. They were not signed in anywhere.'
              : 'Blocked. Signed out of ${_devices(result.sessionsRevoked)}.')
          : 'Unblocked. $name can sign in again.',
    );
    return updated;
  } catch (e) {
    if (context.mounted) {
      _toast(context, '$e'.replaceFirst('Exception: ', ''), isError: true);
    }
    return null;
  }
}

/// Signs the student out of every device without touching their status.
///
/// Light confirm on purpose: nothing is lost and they can sign back in, so a
/// type-the-name step here would teach an admin to click through the one that
/// matters.
Future<bool> confirmSignOutEverywhere(
  BuildContext context,
  AdminStudentModel student,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text('Sign out all devices?'),
      content: const Text(
        'This clears their sessions so they can sign in on a new device. '
        'Their account is not blocked and they can sign back in immediately.',
        style: TextStyle(fontSize: 13.5, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: LmsColors.primary),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return false;

  try {
    final result = await AdminStudentService().revokeSessions(student.id);
    if (context.mounted) {
      _toast(
        context,
        result.revoked == 0
            ? 'They were not signed in anywhere.'
            // The server's own sentence, which already says they can sign in
            // again straight away.
            : result.message,
      );
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      _toast(context, '$e'.replaceFirst('Exception: ', ''), isError: true);
    }
    return false;
  }
}

String _nameOf(AdminStudentModel student) =>
    student.name?.trim().isNotEmpty == true
        ? student.name!.trim()
        : student.email;

/// Turns the owner override on or off, after a confirm that says what it does.
///
/// Returns the flag as the SERVER now stores it, or null if nothing changed
/// (cancelled or failed). The caller adopts that value rather than flipping
/// its own switch.
Future<bool?> confirmSetFullAccess(
  BuildContext context,
  AdminStudentModel student, {
  required bool fullAccess,
}) async {
  final name = _nameOf(student);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(fullAccess
          ? 'Give $name full access?'
          : 'Remove full access from $name?'),
      content: Text(
        fullAccess
            ? 'This unlocks ALL premium content in every course - lessons, '
                'videos, quizzes, mock tests and Rapid Recall - without any '
                'plan or payment. Use it only for owner or staff accounts.\n\n'
                'It applies on their next request; they stay signed in. A '
                'blocked account gets nothing from it until unblocked.'
            : 'They go back to seeing only what their own subscription '
                'opens. Any plan they bought is untouched.\n\n'
                'It applies on their next request; they stay signed in.',
        style: const TextStyle(fontSize: 13.5, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: LmsColors.primary),
          child: Text(fullAccess ? 'Give full access' : 'Remove full access'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return null;

  try {
    final stored = await AdminStudentService().setFullAccess(
      studentId: student.id,
      fullAccess: fullAccess,
    );
    if (context.mounted) {
      _toast(
        context,
        stored
            ? 'Full access on. $name can open all premium content.'
            : 'Full access off for $name.',
      );
    }
    return stored;
  } catch (e) {
    if (context.mounted) {
      _toast(context, '$e'.replaceFirst('Exception: ', ''), isError: true);
    }
    return null;
  }
}

/// Permanently deletes the student, after they type the student's email.
///
/// Returns true only when the server confirmed the delete. The caller then
/// leaves the screen - the student no longer exists.
Future<bool> confirmDeleteStudent(
  BuildContext context,
  AdminStudentModel student,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => _DeleteStudentDialog(student: student),
  );

  if (confirmed != true || !context.mounted) return false;

  try {
    await AdminStudentService().deleteStudent(student.id);
    if (context.mounted) {
      _toast(context, 'Deleted ${_nameOf(student)} permanently.');
    }
    return true;
  } catch (e) {
    if (context.mounted) {
      _toast(context, '$e'.replaceFirst('Exception: ', ''), isError: true);
    }
    return false;
  }
}

/// The type-the-email confirm. A widget of its own so the text controller is
/// disposed with the dialog.
class _DeleteStudentDialog extends StatefulWidget {
  final AdminStudentModel student;

  const _DeleteStudentDialog({required this.student});

  @override
  State<_DeleteStudentDialog> createState() => _DeleteStudentDialogState();
}

class _DeleteStudentDialogState extends State<_DeleteStudentDialog> {
  final _controller = TextEditingController();

  bool get _matches =>
      _controller.text.trim().isNotEmpty &&
      _controller.text.trim().toLowerCase() ==
      widget.student.email.trim().toLowerCase();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final email = widget.student.email;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Delete ${_nameOf(widget.student)} permanently?'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This cannot be undone. The account and everything stored '
              'against it are erased: progress, quiz and test attempts, '
              'saved items, comments, notifications, sessions and '
              'subscription records.\n\n'
              'They are signed out at once. If they sign in with Google '
              'again later, they get a new, empty account.\n\n'
              'To stop them using the app without erasing anything, close '
              'this and block them instead.',
              style: TextStyle(fontSize: 13.5, height: 1.45),
            ),
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 13, color: LmsColors.textDark),
                children: [
                  const TextSpan(text: 'Type '),
                  TextSpan(
                    text: email,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: ' to confirm.'),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                isDense: true,
                hintText: email,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (_matches) Navigator.pop(context, true);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          style: FilledButton.styleFrom(backgroundColor: _blockedColor),
          child: const Text('Delete permanently'),
        ),
      ],
    );
  }
}
