import 'package:client_merchandise_control/features/auth/application/auth_controller.dart';
import 'package:client_merchandise_control/features/auth/domain/auth_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
