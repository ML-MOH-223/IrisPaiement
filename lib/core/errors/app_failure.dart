import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Erreur métier typée traduite en message compréhensible pour l'utilisateur.
class AppFailure implements Exception {
  const AppFailure({
    required this.message,
    this.code = 'unknown',
  });

  final String message;
  final String code;

  @override
  String toString() => message;
}

/// Convertit les exceptions Firebase en [AppFailure] en français.
abstract final class FirebaseErrorMapper {
  static AppFailure fromException(Object error) {
    if (error is AppFailure) {
      return error;
    }

    if (error is FirebaseAuthException) {
      return AppFailure(
        code: error.code,
        message: _mapAuthCode(error.code),
      );
    }

    if (error is FirebaseFunctionsException) {
      final String? serverMessage = error.message?.trim();
      return AppFailure(
        code: error.code,
        message: (serverMessage != null && serverMessage.isNotEmpty)
            ? serverMessage
            : _mapCommonCode(error.code),
      );
    }

    if (error is FirebaseException) {
      return AppFailure(
        code: error.code,
        message: _mapCommonCode(error.code),
      );
    }

    return const AppFailure(
      message: 'Une erreur inattendue est survenue. Veuillez réessayer.',
    );
  }

  static String _mapAuthCode(String code) {
    return switch (code) {
      'invalid-email' => 'L’adresse e-mail saisie n’est pas valide.',
      'user-disabled' =>
        'Ce compte a été désactivé. Contactez l’administration.',
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' =>
        'Adresse e-mail ou mot de passe incorrect.',
      'too-many-requests' =>
        'Trop de tentatives. Veuillez patienter avant de réessayer.',
      'network-request-failed' =>
        'Connexion réseau indisponible. Vérifiez votre accès Internet.',
      'email-already-in-use' =>
        'Cette adresse e-mail est déjà utilisée par un autre compte.',
      'weak-password' =>
        'Le mot de passe est trop faible (minimum 8 caractères).',
      _ => 'Impossible d’effectuer l’authentification ($code).',
    };
  }

  static String _mapCommonCode(String code) {
    return switch (code) {
      'permission-denied' =>
        'Vous n’avez pas les droits nécessaires pour cette action.',
      'unauthenticated' =>
        'Votre session a expiré. Veuillez vous reconnecter.',
      'not-found' || 'object-not-found' =>
        'L’élément demandé est introuvable.',
      'already-exists' =>
        'Cette opération ou cet identifiant existe déjà.',
      'failed-precondition' =>
        'Les conditions métier ne permettent pas d’exécuter cette opération.',
      'invalid-argument' =>
        'Certaines informations saisies sont invalides.',
      'unavailable' =>
        'Service temporairement indisponible. Vérifiez votre connexion.',
      'deadline-exceeded' =>
        'Le délai d’attente a expiré. Veuillez réessayer.',
      _ => 'Une erreur technique est survenue ($code).',
    };
  }
}
