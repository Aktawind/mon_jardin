/// Une erreur de synchro qui ne dit qu'une chose : pas de réseau (hors
/// connexion, Wi-Fi coupé, réseau qui ne répond pas). Elle n'a rien à faire
/// dans le journal des erreurs : la synchro reprendra d'elle-même.
bool isNetworkError(Object error) {
  final text = '$error';
  return const [
    'SocketException',
    'Failed host lookup',
    'Network is unreachable',
    'No address associated with hostname',
    'Connection refused',
    'Connection reset',
    'Connection closed',
    'Connection timed out',
    'Software caused connection abort',
    'HandshakeException',
    'TimeoutException',
  ].any(text.contains);
}
