import 'package:supabase_flutter/supabase_flutter.dart';

import 'user_profile.dart';

class AuthRepository {
  final SupabaseClient _db;
  AuthRepository(this._db);

  bool get hasSession => _db.auth.currentSession != null;

  Future<void> signIn({required String email, required String password}) async {
    await _db.auth.signInWithPassword(email: email.trim().toLowerCase(), password: password);
  }

  Future<void> signOut() => _db.auth.signOut();

  Future<UserProfile> fetchProfile() async {
    final uid = _db.auth.currentUser!.id;
    final row = await _db.from('profiles').select().eq('id', uid).single();
    return UserProfile.fromMap(row);
  }
}
