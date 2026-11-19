import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:grazia_stones/core/di.dart';

/// Confirm, then delete the account and its data on the server (delete-account function). Used by Profile
/// and Settings (guideline 5.1.1(v)).
void confirmDeleteAccount(BuildContext context, WidgetRef ref) {
  showDialog(
    context: context,
    builder: (ctx) {
      return AlertDialog(
        title: Text('Delete Account', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'This permanently deletes your account and all associated data — orders, wishlist, saved designs, addresses. This cannot be undone.',
          style: GoogleFonts.inter(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: GoogleFonts.inter(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white, elevation: 0),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ref.read(authRiverpodProvider.notifier).deleteAccount();
                if (context.mounted) context.go('/login');
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Could not delete account: $e')),
                  );
                }
              }
            },
            child: const Text('Delete Account'),
          ),
        ],
      );
    },
  );
}
