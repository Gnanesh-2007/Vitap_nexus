/// Where the friends server lives. Both values are meant to be public: the publishable key only
/// opens what the database rules allow, and those rules are in supabase/schema.sql.
class SocialConfig {
  static const url = 'https://kurkdhcmkcspmnczitaa.supabase.co';
  static const publishableKey = 'sb_publishable_vMQYgB5uS6OuhhKOj07dLg_XhJUorqy';
  static bool get configured => url.isNotEmpty && publishableKey.isNotEmpty;
}
