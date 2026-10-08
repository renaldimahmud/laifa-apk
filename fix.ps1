$f = (Resolve-Path ".\lib\services\auth_service.dart").Path
$content = [System.IO.File]::ReadAllText($f)

# 1. Bersihkan kode foundPhoto yang salah tempat di checkSession
$badBlockRegex = '(?s)// Ambil URL foto profil dari database[\s\S]*?ChatService\.userAvatars\[cleanNpm\]\s*=\s*_currentPhotoUrl!;\s*\}'
$content = [regex]::Replace($content, $badBlockRegex, "")

# 2. Sisipkan pengambilan foto profil secara presisi di dalam method login()
# Target: tepat setelah pengecekan password dan status di method login()
$loginTargetRegex = "(?s)(Future<bool>\s+login\s*\([\s\S]*?final\s+status\s*=[\s\S]*?_isLoggedIn\s*=\s*true;)"
$correctPhotoCode = @'
$1

        // Ambil URL foto profil dari database saat login berhasil
        String? foundPhoto = (response['foto_url'] ?? response['avatar_url'] ?? response['photo_url'])?.toString().trim();
        if (foundPhoto == null || foundPhoto.isEmpty) {
          try {
            final cp = await Supabase.instance.client
                .from('chat_profiles')
                .select('avatar_url')
                .eq('npm', cleanNpm)
                .maybeSingle();
            if (cp != null && cp['avatar_url'] != null) {
              final url = cp['avatar_url'].toString().trim();
              if (url.isNotEmpty) foundPhoto = url;
            }
          } catch (_) {}
        }
        _currentPhotoUrl = (foundPhoto != null && foundPhoto.isNotEmpty) ? foundPhoto : null;
        if (_currentPhotoUrl != null) {
          ChatService.userAvatars[cleanNpm] = _currentPhotoUrl!;
        }
