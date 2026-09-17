import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../constants/api_constants.dart';
import '../services/call_service.dart';

class VoiceCallScreen extends StatefulWidget {
  final String callId;
  final String channelId;
  final String targetName;
  final String targetNpm;
  final bool isCaller;

  const VoiceCallScreen({
    super.key,
    required this.callId,
    required this.channelId,
    required this.targetName,
    required this.targetNpm,
    required this.isCaller,
  });

  @override
  State<VoiceCallScreen> createState() => _VoiceCallScreenState();
}

class _VoiceCallScreenState extends State<VoiceCallScreen> {
  static const int _maxCallDurationSeconds = 300; // Batas maksimal 5 menit (300 detik)

  RtcEngine? _engine;
  bool _isMuted = false;
  bool _isSpeakerOn = true;
  String _statusText = 'Menghubungkan...';

  Timer? _durationTimer;
  int _callSeconds = 0;
  StreamSubscription<CallSession?>? _sessionSubscription;

  @override
  void initState() {
    super.initState();
    _statusText = widget.isCaller ? 'Memanggil...' : 'Menghubungkan...';
    _initAgora();
    _listenSessionChanges();
  }

  Future<void> _initAgora() async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin mikrofon diperlukan untuk panggilan suara.')),
        );
        Navigator.pop(context);
      }
      return;
    }

    try {
      _engine = createAgoraRtcEngine();
      await _engine!.initialize(
        const RtcEngineContext(
          appId: ApiConstants.agoraAppId,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );

      _engine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            debugPrint('Berhasil masuk channel: ${connection.channelId}');
            if (mounted) {
              setState(() {
                if (!widget.isCaller) {
                  _statusText = 'Terhubung';
                  _startDurationTimer();
                }
              });
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            debugPrint('Lawan bicara terhubung: $remoteUid');
            if (mounted) {
              setState(() {
                _statusText = 'Terhubung';
                _startDurationTimer();
              });
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            debugPrint('Lawan bicara menutup panggilan.');
            _endCall();
          },
        ),
      );

      await _engine!.enableAudio();
      await _engine!.setEnableSpeakerphone(_isSpeakerOn);

      await _engine!.joinChannel(
        token: '',
        channelId: widget.channelId,
        uid: 0,
        options: const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          channelProfile: ChannelProfileType.channelProfileCommunication,
        ),
      );
    } catch (e) {
      debugPrint('Error init Agora: $e');
    }
  }

  void _listenSessionChanges() {
    _sessionSubscription = CallService.streamCallSession(widget.callId).listen((session) {
      if (session == null) return;

      if (session.status == 'rejected' || session.status == 'ended') {
        _cleanupAndPop();
      } else if (session.status == 'accepted' && widget.isCaller && _statusText != 'Terhubung') {
        setState(() {
          _statusText = 'Terhubung';
          _startDurationTimer();
        });
      }
    });
  }

  void _startDurationTimer() {
    if (_durationTimer != null) return;
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;

      setState(() => _callSeconds++);

      // Peringatan sisa 30 detik
      if (_callSeconds == 270) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.orange,
            content: Text('Panggilan akan berakhir dalam 30 detik (batas 5 menit)'),
            duration: Duration(seconds: 4),
          ),
        );
      }

      // Otomatis putus di menit ke-5 (300 detik)
      if (_callSeconds >= _maxCallDurationSeconds) {
        _durationTimer?.cancel();
        _endCall(dueToTimeout: true);
      }
    });
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s / 05:00';
  }

  void _toggleMute() {
    setState(() => _isMuted = !_isMuted);
    _engine?.muteLocalAudioStream(_isMuted);
  }

  void _toggleSpeaker() {
    setState(() => _isSpeakerOn = !_isSpeakerOn);
    _engine?.setEnableSpeakerphone(_isSpeakerOn);
  }

  Future<void> _endCall({bool dueToTimeout = false}) async {
    await CallService.updateStatus(widget.callId, 'ended');
    if (dueToTimeout && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text('Batas waktu panggilan 5 menit telah berakhir.'),
          duration: Duration(seconds: 3),
        ),
      );
    }
    _cleanupAndPop();
  }

  void _cleanupAndPop() {
    _durationTimer?.cancel();
    _sessionSubscription?.cancel();
    _engine?.leaveChannel();
    _engine?.release();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    _sessionSubscription?.cancel();
    _engine?.leaveChannel();
    _engine?.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isNearEnd = _callSeconds >= 270;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _endCall();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0F172A),
        body: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Column(
                  children: [
                    const CircleAvatar(
                      radius: 54,
                      backgroundColor: Color(0xFF1E293B),
                      child: Icon(Icons.person, size: 64, color: Colors.white70),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      widget.targetName,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Pustakawan (NPM: ${widget.targetNpm})',
                      style: const TextStyle(fontSize: 13, color: Colors.white54),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _statusText == 'Terhubung' ? _formatDuration(_callSeconds) : _statusText,
                      style: TextStyle(
                        fontSize: 16,
                        color: _statusText != 'Terhubung'
                            ? Colors.orangeAccent
                            : (isNearEnd ? Colors.redAccent : Colors.greenAccent),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_statusText == 'Terhubung') ...[
                      const SizedBox(height: 6),
                      Text(
                        isNearEnd ? 'Sisa waktu kurang dari 30 detik' : 'Maksimal 5 menit per sesi',
                        style: TextStyle(
                          fontSize: 11,
                          color: isNearEnd ? Colors.redAccent : Colors.white38,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 48),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      iconSize: 32,
                      style: IconButton.styleFrom(
                        backgroundColor: _isMuted ? Colors.white : Colors.white24,
                        padding: const EdgeInsets.all(16),
                      ),
                      icon: Icon(
                        _isMuted ? Icons.mic_off : Icons.mic,
                        color: _isMuted ? Colors.black : Colors.white,
                      ),
                      onPressed: _toggleMute,
                    ),
                    IconButton(
                      iconSize: 36,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        padding: const EdgeInsets.all(18),
                      ),
                      icon: const Icon(Icons.call_end, color: Colors.white),
                      onPressed: () => _endCall(),
                    ),
                    IconButton(
                      iconSize: 32,
                      style: IconButton.styleFrom(
                        backgroundColor: _isSpeakerOn ? Colors.white : Colors.white24,
                        padding: const EdgeInsets.all(16),
                      ),
                      icon: Icon(
                        _isSpeakerOn ? Icons.volume_up : Icons.volume_down,
                        color: _isSpeakerOn ? Colors.black : Colors.white,
                      ),
                      onPressed: _toggleSpeaker,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
