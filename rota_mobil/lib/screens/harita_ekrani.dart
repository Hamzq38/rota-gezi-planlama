import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:http/http.dart' as http;

typedef MekanVerisi = Map<String, dynamic>;
typedef RotaParcasi = ({List<LatLng> points, bool kesikli, int renkIndex});
typedef YolSonucu = ({List<LatLng> points, double distance, double duration});

class HaritaEkrani extends StatefulWidget {
  final LatLng? baslangicNoktasi;
  final LatLng? bitisNoktasi;
  final List<MekanVerisi> rotamListesi;
  final bool isOptimized;
  final Function(LatLng?, LatLng?) onNoktalariGuncelle;
  final VoidCallback onRotayiSifirla;
  final Function(MekanVerisi) rotayaEkleCikar;
  final Function(bool) onToggleOptimize;

  const HaritaEkrani({
    super.key,
    required this.baslangicNoktasi,
    required this.bitisNoktasi,
    required this.rotamListesi,
    required this.isOptimized,
    required this.onNoktalariGuncelle,
    required this.onRotayiSifirla,
    required this.rotayaEkleCikar,
    required this.onToggleOptimize,
  });

  @override
  State<HaritaEkrani> createState() => _HaritaEkraniState();
}

class _HaritaEkraniState extends State<HaritaEkrani> {
  final MapController _mapController = MapController();

  List<MekanVerisi> _onerilenMekanlar = [];
  List<RotaParcasi> _routeSegments = [];
  bool _loading = false;
  bool _sadeceSecilenler = false;
  bool _yerelTiklama = false;
  int _rotaIstekId = 0;

  double? _toplamMesafeKm;
  int? _toplamSureDk;

  final List<Color> _segmentColors = [
    Colors.teal,
    Colors.deepOrange,
    Colors.blue,
    Colors.purple,
    Colors.green,
    Colors.pink,
  ];

  String get _apiKey => dotenv.env['GOOGLE_PLACES_API_KEY'] ?? '';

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

  LatLng _araNokta(LatLng a, LatLng b, double t) {
    return LatLng(
      a.latitude + (b.latitude - a.latitude) * t,
      a.longitude + (b.longitude - a.longitude) * t,
    );
  }

  @override
  void initState() {
    super.initState();
    if (widget.baslangicNoktasi != null && widget.bitisNoktasi != null) {
      _rotaCiziminiGuncelle();
    }
  }

  @override
  void didUpdateWidget(covariant HaritaEkrani oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.baslangicNoktasi == null || widget.bitisNoktasi == null) {
      if (_routeSegments.isNotEmpty || _toplamMesafeKm != null) {
        setState(() {
          _routeSegments = [];
          _toplamMesafeKm = null;
          _toplamSureDk = null;
          if (widget.baslangicNoktasi == null) {
            _onerilenMekanlar = [];
          }
        });
      }
      _yerelTiklama = false;
      return;
    }

    if (_yerelTiklama) {
      _yerelTiklama = false;
      return;
    }

    final noktalarDegisti =
        oldWidget.baslangicNoktasi != widget.baslangicNoktasi ||
        oldWidget.bitisNoktasi != widget.bitisNoktasi;

    if (noktalarDegisti) {
      setState(() {
        _onerilenMekanlar = [];
        _routeSegments = [];
        _toplamMesafeKm = null;
        _toplamSureDk = null;
      });
      _kamerayiRotayaOrtala(widget.baslangicNoktasi!, widget.bitisNoktasi!);
      _rotaCiziminiGuncelle();
    } else if (oldWidget.rotamListesi != widget.rotamListesi) {
      _rotaCiziminiGuncelle();
    }
  }

  void _kamerayiRotayaOrtala(LatLng a, LatLng b) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        final merkez = LatLng(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2,
        );
        _mapController.move(merkez, 11.5);
      } catch (_) {}
    });
  }

  void _haritayaTiklandi(TapPosition pos, LatLng point) {
    if (widget.baslangicNoktasi == null) {
      widget.onNoktalariGuncelle(point, null);
    } else {
      _yerelTiklama = true;
      widget.onNoktalariGuncelle(widget.baslangicNoktasi, point);
      _rotaVeMekanlariGetir(baslangic: widget.baslangicNoktasi!, bitis: point);
    }
  }

  void _geriAl() {
    if (widget.bitisNoktasi != null) {
      setState(() {
        _onerilenMekanlar = [];
        _routeSegments = [];
        _toplamMesafeKm = null;
        _toplamSureDk = null;
      });
      widget.onNoktalariGuncelle(widget.baslangicNoktasi, null);
    } else {
      widget.onRotayiSifirla();
    }
  }

  Future<void> _rotaVeMekanlariGetir({LatLng? baslangic, LatLng? bitis}) async {
    final start = baslangic ?? widget.baslangicNoktasi;
    final end = bitis ?? widget.bitisNoktasi;
    if (start == null || end == null) return;

    setState(() => _loading = true);
    await _rotaCiziminiGuncelle(baslangic: start, bitis: end);
    await _kesintisizYolTaramasiYap(start, end);
    if (mounted) setState(() => _loading = false);
  }

  Future<YolSonucu?> _ikiNoktaRotaGetir(LatLng a, LatLng b) async {
    final coordStr =
        "${a.longitude.toStringAsFixed(6)},${a.latitude.toStringAsFixed(6)};"
        "${b.longitude.toStringAsFixed(6)},${b.latitude.toStringAsFixed(6)}";
    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/$coordStr?overview=full&geometries=geojson',
    );
    try {
      final res = await http.get(url);
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final rota = routes[0];
          final coords = rota['geometry']['coordinates'] as List? ?? [];
          final points = coords
              .map<LatLng>((c) => LatLng(c[1].toDouble(), c[0].toDouble()))
              .toList();
          if (points.isNotEmpty) {
            return (
              points: points,
              distance: (rota['distance'] as num?)?.toDouble() ?? 0,
              duration: (rota['duration'] as num?)?.toDouble() ?? 0,
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  Future<YolSonucu?> _enYakinSahilYolunuBul(
    LatLng a,
    LatLng b, {
    required bool bastan,
  }) async {
    double low = 0.0;
    double high = 1.0;
    YolSonucu? enIyi;

    for (int i = 0; i < 5; i++) {
      final mid = (low + high) / 2;
      final hedef = bastan ? _araNokta(a, b, mid) : _araNokta(b, a, mid);
      final sonuc = bastan
          ? await _ikiNoktaRotaGetir(a, hedef)
          : await _ikiNoktaRotaGetir(hedef, b);

      if (sonuc != null) {
        enIyi = sonuc;
        low = mid;
      } else {
        high = mid;
      }
    }
    return enIyi;
  }

  Future<void> _rotaCiziminiGuncelle({LatLng? baslangic, LatLng? bitis}) async {
    final start = baslangic ?? widget.baslangicNoktasi;
    final end = bitis ?? widget.bitisNoktasi;
    if (start == null || end == null) return;

    final mevcutIstek = ++_rotaIstekId;

    final noktalar = <LatLng>[start];
    for (final m in widget.rotamListesi) {
      final lat = _koordinatAl(m, ['enlem', 'lat', 'latitude']);
      final lng = _koordinatAl(m, ['boylam', 'lng', 'lon', 'longitude']);
      if (lat != null && lng != null) {
        noktalar.add(LatLng(lat, lng));
      }
    }
    noktalar.add(end);

    final coordStr = noktalar
        .map(
          (p) =>
              "${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}",
        )
        .join(";");

    final url = Uri.parse(
      'https://router.project-osrm.org/route/v1/driving/$coordStr?steps=true&geometries=geojson',
    );

    try {
      final response = await http.get(url);
      if (mevcutIstek != _rotaIstekId) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final routes = data['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final rota = routes[0];
          final legs = rota['legs'] as List? ?? [];
          final mesafeMetre = (rota['distance'] as num?)?.toDouble();
          final sureSaniye = (rota['duration'] as num?)?.toDouble();

          final parcaliRota = <RotaParcasi>[];
          for (int i = 0; i < legs.length; i++) {
            final segment = <LatLng>[];
            for (final step in (legs[i]['steps'] as List? ?? [])) {
              for (final c
                  in (step['geometry']['coordinates'] as List? ?? [])) {
                segment.add(LatLng(c[1].toDouble(), c[0].toDouble()));
              }
            }
            if (segment.isNotEmpty) {
              parcaliRota.add((points: segment, kesikli: false, renkIndex: i));
            }
          }

          if (parcaliRota.isNotEmpty && mounted) {
            setState(() {
              _routeSegments = parcaliRota;
              _toplamMesafeKm = mesafeMetre != null
                  ? mesafeMetre / 1000.0
                  : null;
              _toplamSureDk = sureSaniye != null
                  ? (sureSaniye / 60).round()
                  : null;
            });
            return;
          }
        }
      }
    } catch (e) {
      debugPrint("Tekli rota çizim hatası, parça parça deneniyor: $e");
    }

    // Yedek: Ada veya karayolu olmayan durak varsa etap etap çiz ve sahil yoluna bağla
    const mesafeOlcer = Distance();
    final etapIstekleri = <Future<YolSonucu?>>[];
    for (int i = 0; i < noktalar.length - 1; i++) {
      etapIstekleri.add(_ikiNoktaRotaGetir(noktalar[i], noktalar[i + 1]));
    }

    final etapSonuclari = await Future.wait(etapIstekleri);
    if (mevcutIstek != _rotaIstekId || !mounted) return;

    final parcaliRota = <RotaParcasi>[];
    double toplamMetre = 0;
    double toplamSaniye = 0;

    for (int i = 0; i < etapSonuclari.length; i++) {
      final sonuc = etapSonuclari[i];
      if (sonuc != null) {
        parcaliRota.add((points: sonuc.points, kesikli: false, renkIndex: i));
        toplamMetre += sonuc.distance;
        toplamSaniye += sonuc.duration;
      } else {
        final a = noktalar[i];
        final b = noktalar[i + 1];

        final sahiller = await Future.wait([
          _enYakinSahilYolunuBul(a, b, bastan: true),
          _enYakinSahilYolunuBul(a, b, bastan: false),
        ]);
        if (mevcutIstek != _rotaIstekId || !mounted) return;

        final basYol = sahiller[0];
        final sonYol = sahiller[1];

        LatLng denizBas = a;
        LatLng denizSon = b;

        if (basYol != null && basYol.points.length >= 2) {
          parcaliRota.add((
            points: basYol.points,
            kesikli: false,
            renkIndex: i,
          ));
          denizBas = basYol.points.last;
          toplamMetre += basYol.distance;
          toplamSaniye += basYol.duration;
        }

        if (sonYol != null && sonYol.points.length >= 2) {
          denizSon = sonYol.points.first;
        }

        parcaliRota.add((
          points: [denizBas, denizSon],
          kesikli: true,
          renkIndex: i,
        ));
        final denizMesafe = mesafeOlcer.as(
          LengthUnit.Meter,
          denizBas,
          denizSon,
        );
        toplamMetre += denizMesafe;
        toplamSaniye += (denizMesafe / 1000.0) * 180;

        if (sonYol != null && sonYol.points.length >= 2) {
          parcaliRota.add((
            points: sonYol.points,
            kesikli: false,
            renkIndex: i,
          ));
          toplamMetre += sonYol.distance;
          toplamSaniye += sonYol.duration;
        }
      }
    }

    if (mounted) {
      setState(() {
        _routeSegments = parcaliRota;
        _toplamMesafeKm = toplamMetre / 1000.0;
        _toplamSureDk = (toplamSaniye / 60).round();
      });
    }
  }

  Future<void> _kesintisizYolTaramasiYap(LatLng start, LatLng end) async {
    if (_apiKey.isEmpty) return;

    const Distance mesafeOlcer = Distance();
    final tumYolNoktalari = _routeSegments.expand((s) => s.points).toList();
    final taramaNoktalari = <LatLng>[];

    double toplamMesafe = 0;
    if (tumYolNoktalari.length >= 2) {
      for (int i = 0; i < tumYolNoktalari.length - 1; i++) {
        toplamMesafe += mesafeOlcer.as(
          LengthUnit.Meter,
          tumYolNoktalari[i],
          tumYolNoktalari[i + 1],
        );
      }
    } else {
      toplamMesafe = mesafeOlcer.as(LengthUnit.Meter, start, end);
    }

    int radarSayisi = (toplamMesafe / 2500).clamp(6, 12).round();
    double radarAraligi = toplamMesafe / radarSayisi;
    double dinamikYaricap = (radarAraligi * 0.80).clamp(1200.0, 15000.0);
    double minPinMesafesi = (toplamMesafe / 45).clamp(250.0, 2500.0);

    if (tumYolNoktalari.length >= 2) {
      double biriken = 0;
      for (int i = 0; i < tumYolNoktalari.length - 1; i++) {
        biriken += mesafeOlcer.as(
          LengthUnit.Meter,
          tumYolNoktalari[i],
          tumYolNoktalari[i + 1],
        );
        if (biriken >= radarAraligi) {
          taramaNoktalari.add(tumYolNoktalari[i + 1]);
          biriken = 0;
        }
      }
    } else {
      for (int i = 1; i <= radarSayisi; i++) {
        double oran = i / (radarSayisi + 1);
        taramaNoktalari.add(
          LatLng(
            start.latitude + (end.latitude - start.latitude) * oran,
            start.longitude + (end.longitude - start.longitude) * oran,
          ),
        );
      }
    }

    final url = Uri.parse(
      'https://places.googleapis.com/v1/places:searchNearby',
    );
    final headers = {
      'Content-Type': 'application/json',
      'X-Goog-Api-Key': _apiKey,
      'X-Goog-FieldMask':
          'places.id,places.displayName,places.location,places.rating,places.userRatingCount,places.photos,places.editorialSummary,places.primaryTypeDisplayName',
    };

    final Map<String, MekanVerisi> bulunanlar = {};

    final istekler = taramaNoktalari.map((nokta) {
      final body = jsonEncode({
        "includedPrimaryTypes": [
          "tourist_attraction",
          "park",
          "museum",
          "historical_landmark",
          "cultural_center",
          "monument",
          "national_park",
          "garden",
        ],
        "maxResultCount": 8,
        "languageCode": "tr",
        "rankPreference": "POPULARITY",
        "locationRestriction": {
          "circle": {
            "center": {
              "latitude": nokta.latitude,
              "longitude": nokta.longitude,
            },
            "radius": dinamikYaricap,
          },
        },
      });
      return http.post(url, headers: headers, body: body);
    });

    try {
      final yanitlar = await Future.wait(istekler);

      for (final res in yanitlar) {
        if (res.statusCode == 200) {
          final places = jsonDecode(res.body)['places'] as List? ?? [];
          for (final p in places) {
            final String id = p['id'];
            if (bulunanlar.containsKey(id)) continue;

            final int yorumSayisi =
                (p['userRatingCount'] as num?)?.toInt() ?? 0;
            if (yorumSayisi < 30) continue;

            final double lat = (p['location']['latitude'] as num).toDouble();
            final double lng = (p['location']['longitude'] as num).toDouble();
            final LatLng yeniKonum = LatLng(lat, lng);

            if (mesafeOlcer.as(LengthUnit.Meter, yeniKonum, start) <
                    minPinMesafesi ||
                mesafeOlcer.as(LengthUnit.Meter, yeniKonum, end) <
                    minPinMesafesi) {
              continue;
            }

            bool cokYakinVar = bulunanlar.values.any((m) {
              return mesafeOlcer.as(
                    LengthUnit.Meter,
                    yeniKonum,
                    LatLng(m['enlem'], m['boylam']),
                  ) <
                  minPinMesafesi;
            });
            if (cokYakinVar) continue;

            String? resimUrl;
            if (p['photos'] != null && (p['photos'] as List).isNotEmpty) {
              final photoName = p['photos'][0]['name'];
              resimUrl =
                  'https://places.googleapis.com/v1/$photoName/media?maxHeightPx=400&maxWidthPx=400&key=$_apiKey';
            }

            bulunanlar[id] = {
              'id': id,
              'isim': p['displayName']?['text'] ?? 'Mekan',
              'enlem': lat,
              'boylam': lng,
              'puan': p['rating']?.toString() ?? '-',
              'yorum_sayisi': yorumSayisi,
              'kategori':
                  p['primaryTypeDisplayName']?['text'] ?? 'Gezilecek Yer',
              'aciklama': p['editorialSummary']?['text'],
              'resim_url': resimUrl,
            };
          }
        }
      }
    } catch (e) {
      debugPrint("Places API Hatası: $e");
    }

    if (mounted) {
      setState(() => _onerilenMekanlar = bulunanlar.values.toList());
    }
  }

  void _mekanDetayGoster(MekanVerisi m) {
    showModalBottomSheet(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setS) {
          bool eklendiMi = widget.rotamListesi.any(
            (item) => item['id'] == m['id'],
          );
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (m['resim_url'] != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      m['resim_url'],
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  m['isim'] ?? 'Mekan',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "${m['kategori'] ?? 'Mekan'} • ⭐ ${m['puan'] ?? '-'} (${m['yorum_sayisi'] ?? 0} yorum)",
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
                if (m['aciklama'] != null) ...[
                  const SizedBox(height: 8),
                  Text(m['aciklama'], style: const TextStyle(fontSize: 14)),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      widget.rotayaEkleCikar(m);
                      setS(() {});
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: eklendiMi ? Colors.red : Colors.teal,
                    ),
                    child: Text(
                      eklendiMi ? 'Rotadan Çıkar' : 'Rotama Ekle',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  List<Polyline> _polylineleriOlustur() {
    final polylines = <Polyline>[];
    const mesafeOlcer = Distance();

    for (final parca in _routeSegments) {
      if (parca.kesikli && parca.points.length >= 2) {
        final a = parca.points.first;
        final b = parca.points.last;
        final mesafe = mesafeOlcer.as(LengthUnit.Meter, a, b);
        final parcaSayisi = (mesafe / 300).clamp(6, 24).round() * 2;

        for (int i = 0; i < parcaSayisi; i += 2) {
          polylines.add(
            Polyline(
              points: [
                _araNokta(a, b, i / parcaSayisi),
                _araNokta(a, b, (i + 1) / parcaSayisi),
              ],
              color: Colors.blueGrey.shade600,
              strokeWidth: 3.5,
            ),
          );
        }
      } else {
        polylines.add(
          Polyline(
            points: parca.points,
            color: _segmentColors[parca.renkIndex % _segmentColors.length],
            strokeWidth: 4.5,
          ),
        );
      }
    }

    return polylines;
  }

  List<Marker> _pinleriOlustur() {
    final markers = <Marker>[];
    final eklenenIdler = <String>{};

    void mekanPiniEkle(MekanVerisi m) {
      final id = m['id']?.toString() ?? '';
      if (id.isNotEmpty && eklenenIdler.contains(id)) return;

      final lat = _koordinatAl(m, ['enlem', 'lat', 'latitude']);
      final lng = _koordinatAl(m, ['boylam', 'lng', 'lon', 'longitude']);
      if (lat == null || lng == null) return;

      final sira = widget.rotamListesi.indexWhere(
        (item) => item['id'] == m['id'],
      );
      final secili = sira != -1;
      if (_sadeceSecilenler && !secili) return;

      if (id.isNotEmpty) eklenenIdler.add(id);

      markers.add(
        Marker(
          point: LatLng(lat, lng),
          width: 34,
          height: 34,
          child: GestureDetector(
            onTap: () => _mekanDetayGoster(m),
            child: Container(
              decoration: BoxDecoration(
                color: secili ? Colors.teal : Colors.orange[700],
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Center(
                child: secili
                    ? Text(
                        '${sira + 1}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : const Icon(Icons.star, color: Colors.white, size: 16),
              ),
            ),
          ),
        ),
      );
    }

    for (final m in _onerilenMekanlar) {
      mekanPiniEkle(m);
    }
    for (final m in widget.rotamListesi) {
      mekanPiniEkle(m);
    }

    if (widget.baslangicNoktasi != null) {
      markers.add(
        Marker(
          point: widget.baslangicNoktasi!,
          width: 40,
          height: 40,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.green[700],
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Center(
              child: Text(
                'A',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (widget.bitisNoktasi != null) {
      markers.add(
        Marker(
          point: widget.bitisNoktasi!,
          width: 40,
          height: 40,
          child: Container(
            decoration: BoxDecoration(
              color: Colors.red[700],
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
            ),
            child: const Center(
              child: Text(
                'B',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return markers;
  }

  String _sureMetni(int dk) {
    if (dk < 60) return '$dk dk';
    final saat = dk ~/ 60;
    final kalan = dk % 60;
    return kalan == 0 ? '$saat sa' : '$saat sa $kalan dk';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(41.0082, 28.9784),
              initialZoom: 12.0,
              onTap: _haritayaTiklandi,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.rota.app',
              ),
              PolylineLayer(polylines: _polylineleriOlustur()),
              MarkerLayer(markers: _pinleriOlustur()),
            ],
          ),

          Positioned(
            top: 40,
            left: 10,
            right: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.baslangicNoktasi == null
                                    ? "Başlangıç (A) noktasını seçin"
                                    : widget.bitisNoktasi == null
                                    ? "Varış (B) noktasını seçin"
                                    : _onerilenMekanlar.isNotEmpty
                                    ? "${_onerilenMekanlar.length} onaylı mekan bulundu"
                                    : "${widget.rotamListesi.length} duraklı rota yüklendi",
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (widget.baslangicNoktasi != null) ...[
                              TextButton(
                                onPressed: _geriAl,
                                child: const Text("Geri Al"),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _onerilenMekanlar = [];
                                    _routeSegments = [];
                                    _toplamMesafeKm = null;
                                    _toplamSureDk = null;
                                  });
                                  widget.onRotayiSifirla();
                                },
                                child: const Text(
                                  "Sıfırla",
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (_toplamMesafeKm != null && _toplamSureDk != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.directions_car,
                                  size: 16,
                                  color: Colors.teal,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "${_toplamMesafeKm!.toStringAsFixed(1)} km • ${_sureMetni(_toplamSureDk!)} • ${widget.rotamListesi.length} durak",
                                  style: TextStyle(
                                    color: Colors.teal.shade800,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (widget.bitisNoktasi != null)
                  Row(
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text("Sadece Seçtiklerim"),
                              Switch(
                                value: _sadeceSecilenler,
                                onChanged: (v) =>
                                    setState(() => _sadeceSecilenler = v),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_onerilenMekanlar.isEmpty)
                        Card(
                          child: TextButton.icon(
                            onPressed: () => _rotaVeMekanlariGetir(),
                            icon: const Icon(Icons.search, size: 18),
                            label: const Text("Mekan Tara"),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),

          if (_loading)
            Container(
              color: Colors.black26,
              child: const Center(child: CircularProgressIndicator()),
            ),

          Positioned(
            bottom: 20,
            right: 20,
            child: FloatingActionButton.extended(
              onPressed: () => widget.onToggleOptimize(!widget.isOptimized),
              backgroundColor: widget.isOptimized
                  ? Colors.deepOrange
                  : Colors.teal,
              label: Text(
                widget.isOptimized ? "Oto Sırala: Açık" : "Oto Sırala: Kapalı",
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
