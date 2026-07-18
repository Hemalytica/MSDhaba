import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_theme.dart';

class UsersRolesScreen extends StatelessWidget {
  const UsersRolesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Users & Roles',
            style: TextStyle(fontWeight: FontWeight.bold)),
        elevation: 1,
      ),
      body: StreamBuilder<List<AppUser>>(
        stream: AuthService.instance.watchAllUsers(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final users = snap.data!;
          if (users.isEmpty) {
            return const Center(child: Text('No staff accounts yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: users.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final u = users[i];
              final isMe = u.uid == myUid;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            AppColors.primaryOrange.withOpacity(0.15),
                        child: Text(
                          u.name.isNotEmpty ? u.name[0].toUpperCase() : '?',
                          style: const TextStyle(
                              color: AppColors.primaryOrange,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    u.name + (isMe ? ' (You)' : ''),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!u.active) ...[
                                  const SizedBox(width: 6),
                                  const _Tag(
                                      text: 'Disabled',
                                      color: AppColors.errorRed),
                                ],
                              ],
                            ),
                            Text(
                              u.email,
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.mediumGray),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      DropdownButton<AppRole>(
                        value: u.role,
                        underline: const SizedBox(),
                        onChanged: isMe
                            ? null // can't demote/lock yourself out by accident
                            : (role) {
                                if (role == null) return;
                                AuthService.instance.setRole(u.uid, role);
                              },
                        items: AppRole.values
                            .map((r) => DropdownMenuItem(
                                  value: r,
                                  child: Text(r.label,
                                      style: const TextStyle(fontSize: 13)),
                                ))
                            .toList(),
                      ),
                      IconButton(
                        tooltip: isMe
                            ? "You can't disable your own account"
                            : (u.active ? 'Disable account' : 'Enable account'),
                        icon: Icon(
                          isMe
                              ? Icons.lock_outline
                              : (u.active
                                  ? Icons.toggle_on
                                  : Icons.toggle_off_outlined),
                          color: isMe
                              ? AppColors.mediumGray.withOpacity(0.5)
                              : (u.active
                                  ? AppColors.accentGreen
                                  : AppColors.mediumGray),
                          size: 28,
                        ),
                        onPressed: isMe
                            ? null
                            : () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  await AuthService.instance
                                      .setActive(u.uid, !u.active);
                                } catch (e) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        u.active
                                            ? 'Could not disable ${u.name}: $e'
                                            : 'Could not enable ${u.name}: $e',
                                      ),
                                      backgroundColor: AppColors.errorRed,
                                    ),
                                  );
                                }
                              },
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 10, color: color, fontWeight: FontWeight.bold)),
    );
  }
}
