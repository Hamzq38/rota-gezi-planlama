import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

typedef MekanVerisi = Map<String, dynamic>;

class RotamEkrani extends StatelessWidget {
  final LatLng? baslangicNoktasi;
  final LatLng? bitisNoktasi;
  final List<MekanVerisi> rotamListesi;
  final Function(MekanVerisi) rotayaEkleCikar;
  final Function(int, int) rotayiYenidenSirala;
  final bool isOptimized;
  final Function(bool) onToggleOptimize;

  const RotamEkrani({
    super.key,
    required this.baslangicNoktasi,
    required this.bitisNoktasi,
    required this.rotamListesi,
    required this.rotayaEkleCikar,
    required this.rotayiYenidenSirala,
    required this.isOptimized,
    required this.onToggleOptimize,
  });

  double? _koordinatAl(MekanVerisi m, List<String> anahtarlar) {
    for (final k in anahtarlar) {
      final v = m[k];
      if (v is num) return v.toDouble();
      if (v is String) {
        final parsed = double.tryParse(v);
        if (parsed != null) return parsed;
      }
    }
    return null;
  }

  Future<void> _googleMapsAc(BuildContext context, String ulasimModu) async {
    if (baslangicNoktasi == null || bitisNoktasi == null) return;

    final araNoktalar = <String>[];
    for (final m in rotamListesi.take(9)) {
      final lat = _koordinatAl(m, ['lat', 'enlem', 'latitude']);
      final lng = _koordinatAl(m, ['lng', 'lon', 'boylam', 'longitude']);
      if (lat != null && lng != null) {
        araNoktalar.add('$lat,$lng');
      } else if (m['isim'] != null && m['isim'].toString().trim().isNotEmpty) {
        araNoktalar.add(m['isim'].toString().trim());
      }
    }

    final params = <String, String>{
      'api': '1',
      'origin': '${baslangicNoktasi!.latitude},${baslangicNoktasi!.longitude}',
      'destination': '${bitisNoktasi!.latitude},${bitisNoktasi!.longitude}',
      'travelmode': ulasimModu,
    };

    if (araNoktalar.isNotEmpty) {
      params['waypoints'] = araNoktalar.join('|');
    }

    final uri = Uri.https('www.google.com', '/maps/dir/', params);
    final acildi = await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!acildi && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Google Maps açılamadı.')));
    }
  }

  void _navigasyonSecimiGoster(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Google Maps ile Başlat',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.teal,
                child: Icon(Icons.directions_walk, color: Colors.white),
              ),
              title: const Text('Yürüyerek'),
              subtitle: const Text('Yaya rotası ve ara duraklar'),
              onTap: () {
                Navigator.pop(ctx);
                _googleMapsAc(context, 'walking');
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                backgroundColor: Colors.blue,
                child: Icon(Icons.directions_car, color: Colors.white),
              ),
              title: const Text('Araçla'),
              subtitle: const Text('Sürüş rotası ve ara duraklar'),
              onTap: () {
                Navigator.pop(ctx);
                _googleMapsAc(context, 'driving');
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _rotayiKaydetDialog(BuildContext context) {
    final baslikController = TextEditingController();
    bool herkeseAcik = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Rotayı Profile Kaydet'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: baslikController,
                decoration: const InputDecoration(
                  labelText: 'Rota Adı (Örn: Tarihi Yarımada Turu)',
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Herkese Açık Paylaş'),
                subtitle: const Text('Diğer kullanıcılar görebilsin'),
                value: herkeseAcik,
                onChanged: (v) => setS(() => herkeseAcik = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('İptal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final user = Supabase.instance.client.auth.currentUser;
                if (user == null || baslikController.text.trim().isEmpty)
                  return;

                await Supabase.instance.client.from('rotalar').insert({
                  'user_id': user.id,
                  'baslik': baslikController.text.trim(),
                  'baslangic_lat': baslangicNoktasi!.latitude,
                  'baslangic_lng': baslangicNoktasi!.longitude,
                  'bitis_lat': bitisNoktasi!.latitude,
                  'bitis_lng': bitisNoktasi!.longitude,
                  'duraklar': rotamListesi,
                  'is_optimized': isOptimized,
                  'herkese_acik': herkeseAcik,
                });

                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Rota profiline kaydedildi!')),
                  );
                }
              },
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (baslangicNoktasi == null || bitisNoktasi == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Gezi Rotam')),
        body: const Center(
          child: Text(
            'Önce haritadan Başlangıç (A) ve Varış (B) noktası seçin.',
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gezi Rotam'),
        actions: [
          Row(
            children: [
              const Text("Oto Sırala"),
              Switch(value: isOptimized, onChanged: onToggleOptimize),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _rotayiKaydetDialog(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.teal,
                    side: const BorderSide(color: Colors.teal),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.bookmark_add),
                  label: const Text('Kaydet'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _navigasyonSecimiGoster(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.navigation),
                  label: const Text('Yol Tarifi'),
                ),
              ),
            ],
          ),
        ),
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.all(12),
        header: const Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.green,
              child: Text('A', style: TextStyle(color: Colors.white)),
            ),
            title: Text('Başlangıç Noktası'),
          ),
        ),
        footer: const Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.red,
              child: Text('B', style: TextStyle(color: Colors.white)),
            ),
            title: Text('Varış Noktası'),
          ),
        ),
        itemCount: rotamListesi.length,
        onReorder: rotayiYenidenSirala,
        itemBuilder: (context, index) {
          final m = rotamListesi[index];
          return Card(
            key: ValueKey(m['id']),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.teal,
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              title: Text(m['isim']),
              subtitle: Text("${m['kategori']} • ⭐ ${m['puan']}"),
              trailing: IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => rotayaEkleCikar(m),
              ),
            ),
          );
        },
      ),
    );
  }
}
