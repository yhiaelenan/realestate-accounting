import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/errors.dart';
import '../data/auth_repository.dart';
import '../data/user_profile.dart';

sealed class AuthState extends Equatable {
  const AuthState();
  @override
  List<Object?> get props => [];
}

/// بيشيك على الجلسة أول ما التطبيق يفتح
class AuthStarting extends AuthState {
  const AuthStarting();
}

class AuthSignedOut extends AuthState {
  final bool submitting;
  final String? error;
  const AuthSignedOut({this.submitting = false, this.error});
  @override
  List<Object?> get props => [submitting, error];
}

class AuthSignedIn extends AuthState {
  final UserProfile user;
  const AuthSignedIn(this.user);
  @override
  List<Object?> get props => [user];
}

class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _repo;
  AuthCubit(this._repo) : super(const AuthStarting());

  Future<void> start() async {
    if (!_repo.hasSession) {
      emit(const AuthSignedOut());
      return;
    }
    try {
      emit(AuthSignedIn(await _repo.fetchProfile()));
    } catch (_) {
      // الجلسة قديمة أو مفيش نت: نرجّعه لشاشة الدخول
      emit(const AuthSignedOut());
    }
  }

  Future<void> signIn(String email, String password) async {
    emit(const AuthSignedOut(submitting: true));
    try {
      await _repo.signIn(email: email, password: password);
      emit(AuthSignedIn(await _repo.fetchProfile()));
    } catch (e) {
      emit(AuthSignedOut(error: friendlyError(e)));
    }
  }

  Future<void> signOut() async {
    await _repo.signOut();
    emit(const AuthSignedOut());
  }
}
