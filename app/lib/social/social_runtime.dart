import 'social_session.dart';
import 'supabase_backend.dart';

/// The one social session the app uses.
class SocialRuntime {
  static SocialSession? _session;

  static SocialSession get session => _session ??= SocialSession(backend: SupabaseBackend(), vault: SecureKeyVault());

  /// For tests: swap in another session.
  static void useSession(SocialSession? s) => _session = s;
}
