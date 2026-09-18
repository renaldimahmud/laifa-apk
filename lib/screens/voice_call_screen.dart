import 'dart:async';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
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
  static const int _maxCallDurationSeconds = 300; // Maksimal 5 menit

  RtcEngine? _engine;
  AudioPlayer? _ringPlayer;
  bool _isSpeakerOn = false; // Bawaan: earpiece telinga atas
  bool _isMuted = false;
  String _statusText = 'Menghubungkan...';

  Timer? _durationTimer;
  int _callSeconds = 0;
  StreamSubscription<CallSession?>? _sessionSubscription;

  @override
  void initState() {
    super.initState();
    _statusText = widget.isCaller ? 'Memanggil...' : 'Menghubungkan...';

    if (widget.isCaller) {
      _startDialingTone(_isSpeakerOn);
    }

    _initAgora();
    _listenSessionChanges();
  }

  AudioContext _getAudioContext(bool speakerOn) {
    return AudioContext(
      android: AudioContextAndroid(
        isSpeakerphoneOn: speakerOn,
        stayAwake: true,
        contentType: AndroidContentType.speech,
        usageType: AndroidUsageType.voiceCommunication,
        audioMode: AndroidAudioMode.inCommunication,
        audioFocus: AndroidAudioFocus.gainTransient,
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playAndRecord,
        options: {
          AVAudioSessionOptions.allowBluetooth,
          if (speakerOn) AVAudioSessionOptions.defaultToSpeaker,
        },
      ),
    );
  }

  Future<void> _startDialingTone(bool speakerOn) async {
    try {
      final context = _getAudioContext(speakerOn);
      await AudioPlayer.global.setAudioContext(context);

      _ringPlayer = AudioPlayer();
      await _ringPlayer?.setAudioContext(context);
      await _ringPlayer?.setReleaseMode(ReleaseMode.loop);
      await _ringPlayer?.play(AssetSource('audio/dialing_tone1.mp3'));
    } catch (e) {
      debugPrint('Error memutar nada sambung: $e');
    }
  }

  Future<void> _stopDialingTone() async {
    try {
      if (_ringPlayer != null) {
        await _ringPlayer?.stop();
        await _ringPlayer?.dispose();
        _ringPlayer = null;
      }
    } catch (e) {
      debugPrint('Error menghentikan nada sambung: $e');
    }
  }

  Future<void> _initAgora() async {
    final status = await Permission.microphone.request();
    if (status != PermissionStatus.granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin mikrofon diperlukan untuk panggilan suara.')),
        );
      }
      _endCall();
      return;
    }

    try {
      _engine = createAgoraRtcEngine();
      await _engine!.initialize(const RtcEngineContext(
        appId: 'a718d7b0033c46e09e535ec8cff76b05',
        channelProfile: ChannelProfileType.channelProfileCommunication,
      ));

      _engine!.registerEventHandler(
        RtcEngineEventHandler(
          onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
            debugPrint('Bergabung ke saluran Agora: ${connection.channelId}');
            // Sinkronkan rute speaker saat bergabung
            _engine?.setEnableSpeakerphone(_isSpeakerOn);

            if (!widget.isCaller && mounted) {
              setState(() {
                _statusText = 'Terhubung';
                _startDurationTimer();
              });
            }
          },
          onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
            debugPrint('Lawan bicara terhubung: $remoteUid');
            _stopDialingTone();
            if (mounted) {
              setState(() {
                _statusText = 'Terhubung';
                _startDurationTimer();
              });
            }
          },
          onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
            debugPrint('Lawan bicara menutup panggilan.');
            _stopDialingTone();
            _endCall();
          },
        ),
      );

      await _engine!.enableAudio();
      
      try {
        await _engine!.setDefaultAudioRouteToSpeakerphone(_isSpeakerOn);
      } catch (e) {
        debugPrint('Agora default audio route error: $e');
      }

      await _engine!.joinChannel(
        token: '',
        channelId: widget.channelId,
        uid: 0,
        options: const ChannelMediaOptions(
          clientRoleType: ClientRoleType.clientRoleBroadcaster,
          autoSubscribeAudio: true,
        ),
      );
    } catch (e) {
      debugPrint('Agora init error: $e');
    }
  }

  void _listenSessionChanges() {
    _sessionSubscription = CallService.streamCallSession(widget.callId).listen((session) {
      if (session == null) return;

      if (session.status == 'rejected' || session.status == 'ended') {
        _stopDialingTone();
        _cleanupAndPop();
      } else if (session.status == 'accepted' && widget.isCaller && _statusText != 'Terhubung') {
        _stopDialingTone();
        if (mounted) {
          setState(() {
            _statusText = 'Terhubung';
            _startDurationTimer();
          });
        }
      }
    });
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      setState(() {
        _callSeconds++;
        if (_callSeconds >= _maxCallDurationSeconds) {
          _durationTimer?.cancel();
          _endCall(dueToTimeout: true);
        }
      });
    });
  }

  String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _endCall({bool dueToTimeout = false}) async {
    await _stopDialingTone();
    await CallService.updateStatus(widget.callId, 'ended');
    if (dueToTimeout && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Panggilan selesai (batas maksimal 5 menit tercapai)'),
          backgroundColor: Colors.orange,
        ),
      );
    }
    _cleanupAndPop();
  }

  void _cleanupAndPop() {
    _stopDialingTone();
    _durationTimer?.cancel();
    _sessionSubscription?.cancel();
    _engine?.leaveChannel();
    _engine?.release();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _toggleMute() async {
    final next = !_isMuted;
    await _engine?.muteLocalAudioStream(next);
    setState(() => _isMuted = next);
  }

  Future<void> _toggleSpeaker() async {
    final next = !_isSpeakerOn;

    // 1. Ubah status state UI seketika
    setState(() => _isSpeakerOn = next);

    // 2. Jika nada sambung sedang berdering, restart pemutar dengan rute baru seketika
    if (_ringPlayer != null) {
      try {
        await _ringPlayer?.stop();
        final context = _getAudioContext(next);
        await AudioPlayer.global.setAudioContext(context);
        await _ringPlayer?.setAudioContext(context);
        await _ringPlayer?.play(AssetSource('audio/dialing_tone1.mp3'));
      } catch (e) {
        debugPrint('Gagal alihkan nada dering: $e');
      }
    }

    // 3. Sinkronkan ke Agora RTC
    try {
      await _engine?.setEnableSpeakerphone(next);
    } catch (e) {
      debugPrint('Agora speaker switch note: $e');
    }
  }

  @override
  void dispose() {
    _stopDialingTone();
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
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _endCall();
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF101D25),
        body: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const SizedBox(height: 20),
              Column(
                children: [
                  CircleAvatar(
                    radius: 54,
                    backgroundColor: const Color(0xFF0D47A1),
                    child: Text(
                      widget.targetName.isNotEmpty ? widget.targetName[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 44, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.targetName,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'User ID: ${widget.targetNpm}',
                    style: const TextStyle(fontSize: 13, color: Colors.white54),
                  ),
                  const SizedBox(height: 10),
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
              Padding(
                padding: const EdgeInsets.only(bottom: 40),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      iconSize: 32,
                      icon: Icon(
                        _isMuted ? Icons.mic_off : Icons.mic,
                        color: _isMuted ? Colors.redAccent : Colors.white,
                      ),
                      onPressed: _toggleMute,
                    ),
                    FloatingActionButton(
                      backgroundColor: Colors.red,
                      elevation: 4,
                      onPressed: () => _endCall(),
                      child: const Icon(Icons.call_end, color: Colors.white, size: 30),
                    ),
                    IconButton(
                      iconSize: 32,
                      icon: Icon(
                        _isSpeakerOn ? Icons.volume_up : Icons.volume_off,
                        color: _isSpeakerOn ? Colors.greenAccent : Colors.white,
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
