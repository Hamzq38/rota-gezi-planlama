import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef MekanVerisi = Map<String, dynamic>;

class KesfetEkrani extends StatefulWidget {
  final Function(LatLng, LatLng, List<MekanVerisi>, bool) onRotaYukle;

  const KesfetEkrani({super.key, required this.onRotaYukle});

  @override
  State<KesfetEkrani> createState() => _KesfetEkraniState();
}

class _KesfetEkraniState extends State<KesfetEkrani> {
  final _supabase = Supabase.instance.client;
  final _aramaController = TextEditingController();

  List<MekanVerisi> _tumRotalar = [];
  String _aramaMetni = '';
  bool _yukleniyor = true;
  String? _hata;

  @override
  void initState() {
    super.initState();
    _rotalariYukle();
  }

  @override
  void dispose() {
    _aramaController.dispose();
    super.dispose();
  }

  Future<void> _rotalariYukle() async {
    setState(() {
      _yukleniyor = true;
      _hata = null;
    });

    try {
      final res = await _supabase
          .from('rotalar')
          .select()
          .eq('herkese_acik', true)
          .order('olusturulma_tarihi', ascending: false);

      if (!mounted) return;
      setState(() {
        _tumRotalar = List<MekanVerisi>.from(res);
        _yukleniyor = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hata = 'Rotalar yüklenemedi. İnternetini kontrol edip tekrar dene.';
        _yukleniyor = false;
      });
    }
  }

  List<MekanVerisi> get _filtreliRotalar {
    final sorgu = _aramaMetni.trim().toLowerCase();
    if (sorgu.isEmpty) return _tumRotalar;

    return _tumRotalar.where((r) {
      final baslik = (r['baslik'] ?? '').toString().toLowerCase();
      if (baslik.contains(sorgu)) return true;

      final duraklar = (r['duraklar'] as List?) ?? [];
      return duraklar.any(
        (d) => (d['isim'] ?? '').toString().toLowerCase().contains(sorgu),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final rotalar = _filtreliRotalar;
    final benimId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Keşfet'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Yenile',
            onPressed: _rotalariYukle,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              controller: _aramaController,
              onChanged: (v) => setState(() => _aramaMetni = v),
              decoration: InputDecoration(
                hintText: 'Rota veya durak ara...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _aramaMetni.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _aramaController.clear();
                          setState(() => _aramaMetni = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          Expanded(
            child: _yukleniyor
                ? const Center(child: CircularProgressIndicator())
                : _hata != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_hata!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: _rotalariYukle,
                              child: const Text('Tekrar Dene'),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _rotalariYukle,
                        child: rotalar.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 120),
                                  Center(
                                    child: Text(
                                      'Herkese açık paylaşılmış rota bulunamadı.',
                                    ),
                                  ),
                                ],
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                                itemCount: rotalar.length,
                                itemBuilder: (context, index) {
                                  final r = rotalar[index];
                                  final duraklar = List<MekanVerisi>.from(
                                    (r['duraklar'] as List? ?? []).map(
                                      (e) => MekanVerisi.from(e),
                                    ),
                                  );
                                  final benimRotam = r['user_id'] == benimId;
                                  final durakIsimleri = duraklar
                                      .take(3)
                                      .map((d) => d['isim']?.toString() ?? '')
                                      .where((s) => s.isNotEmpty)
                                      .join(' • ');

                                  return Card(
                                    margin: const EdgeInsets.symmetric(vertical: 6),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () {
                                        widget.onRotaYukle(
                                          LatLng(
                                            (r['baslangic_lat'] as num).toDouble(),
                                            (r['baslangic_lng'] as num).toDouble(),
                                          ),
                                          LatLng(
                                            (r['bitis_lat'] as num).toDouble(),
                                            (r['bitis_lng'] as num).toDouble(),
                                          ),
                                          duraklar,
                                          r['is_optimized'] ?? true,
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.public,
                                                  color: Colors.teal,
                                                  size: 20,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    r['baslik'] ?? 'İsimsiz Rota',
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                                if (benimRotam)
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.teal.shade50,
                                                      borderRadius:
                                                          BorderRadius.circular(8),
                                                    ),
                                                    child: Text(
                                                      'Senin',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: Colors.teal.shade700,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              durakIsimleri.isNotEmpty
                                                  ? '$durakIsimleri${duraklar.length > 3 ? ' (+${duraklar.length - 3})' : ''}'
                                                  : 'Sadece başlangıç ve varış noktası',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: Colors.grey.shade700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.spaceBetween,
                                              children: [
                                                Text(
                                                  '${duraklar.length} durak',
                                                  style: TextStyle(
                                                    color: Colors.grey.shade600,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                                const Row(
                                                  children: [
                                                    Text(
                                                      'Haritada Aç',
                                                      style: TextStyle(
                                                        color: Colors.teal,
                                                        fontWeight: FontWeight.w600,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                    SizedBox(width: 4),
                                                    Icon(
                                                      Icons.arrow_forward,
                                                      size: 16,
                                                      color: Colors.teal,
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }
}