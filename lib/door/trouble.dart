enum TroubleKind {
  /// nobody answers, or the answer was lost on the way
  noConnection,

  /// the key is not the one of this Mac
  unpaired,

  /// Tailscale answers, and Oracle One behind it is not open
  shut,

  /// somebody answers, and it is not Oracle One
  notOracleOne,

  /// the question was answered somewhere else, or another one stands there now
  late,

  /// the address is none that this app will speak to
  badAddress,

  /// the Mac said no, in words of its own
  refused,
}

class DoorTrouble implements Exception {
  const DoorTrouble(this.kind, {this.status = 0, this.message = ''});
  final TroubleKind kind;
  final int status;
  final String message;

  static const noConnection = DoorTrouble(TroubleKind.noConnection);

  /// It was on its way when the line went: it may have arrived. Nobody knows, so it is not sent again by itself.
  bool get mayHaveArrived => kind == TroubleKind.noConnection || status == 502 || status == 503 || status == 504;

  @override
  String toString() => 'DoorTrouble(${kind.name}, $status, $message)';
}
