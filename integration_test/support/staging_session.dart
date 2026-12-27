import 'dart:convert';

import 'package:client_merchandise_control/features/auth/application/auth_controller.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Session;

/// Prima di una revoca globale, verificare l'intera coda e ciascun titolare.
Future<void> verifyRevocationOwners(
  List<String> pending, {
  required Set<String> owners,
  required Future<String?> Function(String) verify,
}) async {
  if (pending.isEmpty) throw StateError('Coda di revoca vuota');
  final sessions = pending.map((value) {
    final session = Session.fromJson(jsonDecode(value) as Map<String, dynamic>);
    if (session == null ||
        session.expiresAt == null ||
        session.isExpired ||
        session.user.isAnonymous ||
        !owners.contains(session.user.id)) {
      throw StateError('Sessione fuori perimetro');
    }
    return session;
  }).toList();
  for (final session in sessions) {
    if (await verify(session.accessToken) != session.user.id) {
      throw StateError('Identità non confermata');
    }
  }
}

/// Anche un errore di preflight dopo il callback deve passare dal journal
/// dell'app. Mai eliminare la sessione o revocare un altro account.
Future<void> withStagingSessionCleanup(
  ProviderContainer container, {
  required String? Function() verifiedOwner,
  required String? Function() sdkOwner,
  required Future<void> Function() exercise,
}) async {
  try {
    await exercise();
  } finally {
    final owner = verifiedOwner();
    if (owner != null) {
      final state = container.read(authControllerProvider);
      if (state is AuthAuthenticated &&
          state.customer.subjectId == owner &&
          sdkOwner() == owner) {
        await container.read(authControllerProvider.notifier).signOut();
      }
    }
  }
}
