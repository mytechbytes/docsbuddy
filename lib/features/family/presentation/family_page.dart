import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/text_prompt.dart';
import '../../../core/widgets/loader.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/feedback.dart';
import '../application/family_controller.dart';
import '../domain/family_models.dart';
import 'widgets/family_widgets.dart';
import '../../../core/l10n/l10n.dart';
import 'family_names.dart';
import '../../../core/theme/app_theme.dart';

class FamilyPage extends ConsumerWidget {
  const FamilyPage({super.key});

  FamilyController _family(WidgetRef ref) => ref.read(familyControllerProvider.notifier);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(familyControllerProvider);

    return Scaffold(
      backgroundColor: context.palette.background,
      appBar: AppBar(
        backgroundColor: context.palette.background,
        elevation: 0,
        title: Text(context.l10n.commonFamily, style: TextStyle(fontWeight: FontWeight.w800, color: context.palette.text)),
        iconTheme: IconThemeData(color: context.palette.text),
        actions: [
          // More than one family: a way to work in another, and to start or join one.
          if ((ref.watch(myFamiliesProvider).value?.length ?? 0) > 1)
            IconButton(
              tooltip: context.l10n.familySwitch,
              icon: const Icon(Icons.swap_horiz),
              onPressed: () => _switchSheet(context, ref),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(familyControllerProvider.notifier).refresh(),
        child: state.when(
          loading: () => LoadingView(message: context.l10n.loadingFamily),
          error: (e, _) => FamilyErrorState(message: context.failureText(e), onRetry: () => _family(ref).refresh()),
          data: (view) => !view.hasFamily
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    FamilyEmptyState(
                      onCreate: () => _createDialog(context, ref),
                      onJoin: () => _joinDialog(context, ref),
                    ),
                  ],
                )
              : FamilyOverview(
                  view: view,
                  onInvite: () => _inviteSheet(context, ref),
                  onLeave: () => _leave(context, ref),
                  onChangeRole: (m) => _changeRole(context, ref, m),
                  onRemove: (m) => _removeMember(context, ref, m),
                  onMakeOwner: (m) => _makeOwner(context, ref, m),
                ),
        ),
      ),
    );
  }

  Future<void> _createDialog(BuildContext context, WidgetRef ref) async {
    final name = await showTextPrompt(
      context,
      title: context.l10n.familyCreateTitle,
      confirmLabel: context.l10n.commonCreate,
      hint: context.l10n.familyNameHint,
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    await runAction(context, () => _family(ref).createFamily(name), loading: context.l10n.loadingCreatingFamily);
  }

  Future<void> _joinDialog(BuildContext context, WidgetRef ref) async {
    final code = await showTextPrompt(
      context,
      title: context.l10n.familyJoinTitle,
      confirmLabel: context.l10n.familyJoin,
      hint: context.l10n.familyInviteCodeHint,
      capitalization: TextCapitalization.characters,
    );
    if (code == null || code.trim().isEmpty || !context.mounted) return;
    await runAction(
      context,
      () => _family(ref).acceptInvite(code),
      loading: context.l10n.loadingJoiningFamily,
      success: context.l10n.familyJoined,
    );
  }

  Future<void> _inviteSheet(BuildContext context, WidgetRef ref) async {
    final role = await _pickRole(context, context.l10n.familyInviteAsTitle, FamilyRole.member);
    if (role == null || !context.mounted) return;
    FamilyInvite? invite;
    await runAction(
      context,
      () async => invite = await _family(ref).invite(role),
      loading: context.l10n.loadingCreatingInvite,
    );
    if (invite == null || !context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => InviteSheet(invite: invite!),
    );
  }

  Future<void> _changeRole(BuildContext context, WidgetRef ref, FamilyMember member) async {
    final role = await _pickRole(context, context.l10n.familyChangeRoleTitle(member.displayName), member.role);
    if (role == null || !context.mounted) return;
    await runAction(context, () => _family(ref).changeRole(member, role), loading: context.l10n.loadingUpdatingRole);
  }

  /// Asks which of the roles an admin can give; null when the person backs out. [current] is ticked.
  Future<FamilyRole?> _pickRole(BuildContext context, String title, FamilyRole current) {
    return showModalBottomSheet<FamilyRole>(
      context: context,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.palette.text)),
            ),
            for (final r in FamilyRole.assignable)
              ListTile(
                title: Text(r.displayName(context), style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.text)),
                subtitle: Text(
                  r.description(context),
                  style: TextStyle(fontSize: 12, color: context.palette.textMuted),
                ),
                trailing: r == current ? Icon(Icons.check, color: context.palette.success) : null,
                onTap: () => Navigator.pop(ctx, r),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _switchSheet(BuildContext context, WidgetRef ref) async {
    final families = ref.read(myFamiliesProvider).value ?? const <Family>[];
    final activeId = ref.read(familyControllerProvider).value?.family?.id;
    final picked = await showModalBottomSheet<Family>(
      context: context,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(context.l10n.familySwitchTitle,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: context.palette.text)),
            ),
            for (final f in families)
              ListTile(
                leading: Icon(Icons.home_outlined, color: context.palette.text),
                title: Text(f.name, style: TextStyle(fontWeight: FontWeight.w600, color: context.palette.text)),
                trailing: f.id == activeId ? Icon(Icons.check, color: context.palette.success) : null,
                onTap: () => Navigator.pop(ctx, f),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !context.mounted) return;
    await runAction(context, () => _family(ref).switchTo(picked), loading: context.l10n.loadingSwitchingFamily);
  }

  Future<void> _makeOwner(BuildContext context, WidgetRef ref, FamilyMember member) async {
    final sure = await confirmDialog(
      context,
      title: context.l10n.familyMakeOwnerTitle,
      message: context.l10n.familyMakeOwnerMessage(member.displayName),
      action: context.l10n.familyMakeOwner,
      color: context.palette.accent,
    );
    if (!sure || !context.mounted) return;
    await runAction(context, () => _family(ref).makeOwner(member), loading: context.l10n.loadingTransferringOwnership);
  }

  Future<void> _removeMember(BuildContext context, WidgetRef ref, FamilyMember member) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.familyRemoveTitle),
        content: Text(context.l10n.familyRemoveMessage(member.displayName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.familyRemove),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    await runAction(context, () => _family(ref).removeMember(member), loading: context.l10n.loadingRemovingMember);
  }

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.l10n.familyLeaveTitle),
        content: Text(context.l10n.familyLeaveMessage),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.l10n.commonCancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.l10n.familyLeave),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;
    await runAction(context, () => _family(ref).leave(), loading: context.l10n.loadingLeavingFamily);
  }
}
