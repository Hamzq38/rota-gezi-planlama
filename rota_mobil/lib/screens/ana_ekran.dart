import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'harita_ekrani.dart';
import 'kesfet_ekrani.dart';
import 'rotam_ekrani.dart';
import 'profil_ekrani.dart';

typedef MekanVerisi = Map<String, dynamic>;

class AnaEkran extends StatefulWidget {
  const AnaEkran({super.key});

  @override
  State<AnaEkran> createState() => _AnaEkranState();
}

class _AnaEkranState extends State<AnaEkran> {
  final Distance _mesafeOlcer = const Distance();

  int _seciliSayfa = 0;
  LatLng? _baslangic;
  LatLng? _bitis;
  List<MekanVerisi> _manuelListe = [];
  List<MekanVerisi> _rotamListesi = [];
  bool _isOptimized = true;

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

  LatLng? _mekanKonumu(MekanVerisi m) {
    final lat = _koordinatAl(m, ['lat', 'enlem', 'latitude']);
    final lng = _koordinatAl(m, ['lng', 'lon', 'boylam', 'longitude']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  List<MekanVerisi> _rotayiOptimizeEt(
    LatLng? a,
    LatLng? b,
    List<MekanVerisi> liste,
  ) {
    if (a == null || b == null || liste.length < 2) {
      return List<MekanVerisi>.from(liste);
    }

    final konumlular = <MekanVerisi>[];
    final konumsuzlar = <MekanVerisi>[];
    for (final m in liste) {
      if (_mekanKonumu(m) != null) {
        konumlular.add(m);
      } else {
        konumsuzlar.add(m);
      }
    }

    if (konumlular.length < 2) {
      return [...konumlular, ...konumsuzlar];
    }

    final kalanlar = List<MekanVerisi>.from(konumlular);
    final sirali = <MekanVerisi>[];
    LatLng mevcut = a;

    while (kalanlar.isNotEmpty) {
      int enYakinIndex = 0;
      double enKisa = double.infinity;

      for (int i = 0; i < kalanlar.length; i++) {
        final hedef = _mekanKonumu(kalanlar[i])!;
        final d = _mesafeOlcer.as(LengthUnit.Meter, mevcut, hedef);
        if (d < enKisa) {
          enKisa = d;
          enYakinIndex = i;
        }
      }

      final secilen = kalanlar.removeAt(enYakinIndex);
      sirali.add(secilen);
      mevcut = _mekanKonumu(secilen)!;
    }

    bool iyilesti = true;
    int tur = 0;
    final n = sirali.length;

    while (iyilesti && tur < 100) {
      iyilesti = false;
      tur++;

      for (int i = 0; i < n - 1; i++) {
        for (int j = i + 1; j < n; j++) {
          final onceki = i == 0 ? a : _mekanKonumu(sirali[i - 1])!;
          final noktaI = _mekanKonumu(sirali[i])!;
          final noktaJ = _mekanKonumu(sirali[j])!;
          final sonraki = j == n - 1 ? b : _mekanKonumu(sirali[j + 1])!;

          final mevcutMesafe =
              _mesafeOlcer.as(LengthUnit.Meter, onceki, noktaI) +
              _mesafeOlcer.as(LengthUnit.Meter, noktaJ, sonraki);

          final yeniMesafe =
              _mesafeOlcer.as(LengthUnit.Meter, onceki, noktaJ) +
              _mesafeOlcer.as(LengthUnit.Meter, noktaI, sonraki);

          if (yeniMesafe + 1.0 < mevcutMesafe) {
            final ters = sirali.sublist(i, j + 1).reversed.toList();
            sirali.replaceRange(i, j + 1, ters);
            iyilesti = true;
          }
        }
      }
    }

    return [...sirali, ...konumsuzlar];
  }

  void _aktifListeyiGuncelle() {
    _rotamListesi = _isOptimized
        ? _rotayiOptimizeEt(_baslangic, _bitis, _manuelListe)
        : List<MekanVerisi>.from(_manuelListe);
  }

  void _noktalariGuncelle(LatLng? a, LatLng? b) {
    setState(() {
      _baslangic = a;
      _bitis = b;
      if (_isOptimized) {
        _aktifListeyiGuncelle();
      }
    });
  }

  void _rotayiSifirla() {
    setState(() {
      _baslangic = null;
      _bitis = null;
      _manuelListe = [];
      _rotamListesi = [];
    });
  }

  void _rotayaEkleCikar(MekanVerisi mekan) {
    setState(() {
      final index = _manuelListe.indexWhere((m) => m['id'] == mekan['id']);
      if (index != -1) {
        _manuelListe.removeAt(index);
      } else {
        _manuelListe.add(mekan);
      }
      _aktifListeyiGuncelle();
    });
  }

  void _rotayiYenidenSirala(int eskiSira, int yeniSira) {
    setState(() {
      if (eskiSira < yeniSira) yeniSira -= 1;
      final guncel = List<MekanVerisi>.from(_rotamListesi);
      final mekan = guncel.removeAt(eskiSira);
      guncel.insert(yeniSira, mekan);
      _manuelListe = guncel;
      _rotamListesi = List<MekanVerisi>.from(_manuelListe);
      _isOptimized = false;
    });
  }

  void _otoSiralamayiDegistir(bool val) {
    setState(() {
      _isOptimized = val;
      _aktifListeyiGuncelle();
    });
  }

  void _kayitliRotayiYukle(
    LatLng a,
    LatLng b,
    List<MekanVerisi> liste,
    bool opt,
  ) {
    setState(() {
      _baslangic = a;
      _bitis = b;
      _isOptimized = opt;
      _manuelListe = List<MekanVerisi>.from(liste);
      _aktifListeyiGuncelle();
      _seciliSayfa = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _seciliSayfa,
        children: [
          HaritaEkrani(
            baslangicNoktasi: _baslangic,
            bitisNoktasi: _bitis,
            rotamListesi: _rotamListesi,
            isOptimized: _isOptimized,
            onNoktalariGuncelle: _noktalariGuncelle,
            onRotayiSifirla: _rotayiSifirla,
            rotayaEkleCikar: _rotayaEkleCikar,
            onToggleOptimize: _otoSiralamayiDegistir,
          ),
          _seciliSayfa == 1
              ? KesfetEkrani(onRotaYukle: _kayitliRotayiYukle)
              : const SizedBox.shrink(),
          RotamEkrani(
            baslangicNoktasi: _baslangic,
            bitisNoktasi: _bitis,
            rotamListesi: _rotamListesi,
            rotayaEkleCikar: _rotayaEkleCikar,
            rotayiYenidenSirala: _rotayiYenidenSirala,
            isOptimized: _isOptimized,
            onToggleOptimize: _otoSiralamayiDegistir,
          ),
          _seciliSayfa == 3
              ? ProfilEkrani(onRotaYukle: _kayitliRotayiYukle)
              : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: _seciliSayfa,
        selectedItemColor: Colors.teal,
        onTap: (i) => setState(() => _seciliSayfa = i),
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Harita'),
          const BottomNavigationBarItem(
            icon: Icon(Icons.explore),
            label: 'Keşfet',
          ),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: _rotamListesi.isNotEmpty,
              label: Text('${_rotamListesi.length}'),
              child: const Icon(Icons.route),
            ),
            label: 'Rotam',
          ),
          const BottomNavigationBarItem(
            icon: Icon(Icons.person),
            label: 'Profilim',
          ),
        ],
      ),
    );
  }
}
