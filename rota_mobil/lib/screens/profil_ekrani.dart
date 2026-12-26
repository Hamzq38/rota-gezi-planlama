import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef MekanVerisi = Map<String, dynamic>;

class ProfilEkrani extends StatefulWidget {
  final Function(LatLng, LatLng, List<MekanVerisi>, bool) onRotaYukle;

  const ProfilEkrani({super.key, required this.onRotaYukle});

  @override
  State<ProfilEkrani> createState() => _ProfilEkraniState();
}

class _ProfilEkraniState extends State<ProfilEkrani> {
  final _supabase = Supabase.instance.client;

  Future<List<MekanVerisi>> _rotalariGetir() async {
    final userId = _supabase.auth.currentUser!.id;
    final res = await _supabase
        .from('rotalar')
        .select()
        .eq('user_id', userId)
        .order('olusturulma_tarihi', ascending: false);
    return List<MekanVerisi>.from(res);
  }

  Future<void> _paylasimDurumuDegistir(String rotaId, bool mevcutDurum) async {
    await _supabase
        .from('rotalar')
        .update({'herkese_acik': !mevcutDurum})
        .eq('id', rotaId);
    setState(() {});
  }

  Future<void> _rotaSil(String rotaId) async {
    await _supabase.from('rotalar').delete().eq('id', rotaId);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final user = _supabase.auth.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profilim'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.red),
            onPressed: () async => await _supabase.auth.signOut(),
          ),
        ],
      ),
      body: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.teal,
              child: Text(
                (user?.email ?? 'U')[0].toUpperCase(),
                style: const TextStyle(color: Colors.white),
              ),
            ),
            title: Text(user?.userMetadata?['full_name'] ?? 'Gezgin'),
            subtitle: Text(user?.email ?? ''),
          ),
          const Divider(),
          const Padding(
            padding: EdgeInsets.all(12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Kayıtlı Rotalarım',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<MekanVerisi>>(
              future: _rotalariGetir(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final rotalar = snapshot.data ?? [];
                if (rotalar.isEmpty) {
                  return const Center(child: Text('Henüz kayıtlı rotan yok.'));
                }
                return ListView.builder(
                  itemCount: rotalar.length,
                  itemBuilder: (context, index) {
                    final r = rotalar[index];
                    final duraklar = List<MekanVerisi>.from(
                      r['duraklar'] ?? [],
                    );
                    final acikMi = r['herkese_acik'] as bool? ?? false;

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: ListTile(
                        title: Text(r['baslik']),
                        subtitle: Text(
                          '${duraklar.length} durak • ${acikMi ? "Herkese Açık" : "Gizli"}',
                        ),
                        onTap: () {
                          widget.onRotaYukle(
                            LatLng(r['baslangic_lat'], r['baslangic_lng']),
                            LatLng(r['bitis_lat'], r['bitis_lng']),
                            duraklar,
                            r['is_optimized'] ?? true,
                          );
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(
                                acikMi ? Icons.public : Icons.lock,
                                color: acikMi ? Colors.teal : Colors.grey,
                              ),
                              onPressed: () =>
                                  _paylasimDurumuDegistir(r['id'], acikMi),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              onPressed: () => _rotaSil(r['id']),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
