<?php
// Lista los GPX de la carpeta gpx/ (lista blanca: solo los ficheros que existen)
$dir = __DIR__ . '/gpx';
$rutas = [];
foreach (glob($dir . '/*.gpx') as $f) {
  $id = basename($f, '.gpx');
  $nombre = $id;
  $xml = @simplexml_load_file($f);
  if ($xml && isset($xml->metadata->name)) {
    $nombre = (string)$xml->metadata->name;
  } elseif ($xml && isset($xml->trk->name)) {
    $nombre = (string)$xml->trk->name;
  }
  $rutas[$id] = $nombre;
}
asort($rutas);

$sel = $_GET['ruta'] ?? array_key_first($rutas);
if (!isset($rutas[$sel])) {
  $sel = array_key_first($rutas);
}
$h = fn($s) => htmlspecialchars($s, ENT_QUOTES, 'UTF-8');
?>
<!DOCTYPE html>
<html lang="es">

<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Rutas · Alto Campoo</title>
  <link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css">
  <style>
    body {
      font-family: system-ui, sans-serif;
      margin: 0;
    }

    header {
      padding: 10px 16px;
      display: flex;
      gap: 12px;
      align-items: center;
      flex-wrap: wrap;
      background: #17324d;
      color: #fff;
    }

    header h1 {
      font-size: 18px;
      margin: 0;
    }

    select {
      padding: 6px;
      font-size: 15px;
    }

    #mapa {
      height: 55vh;
    }

    #datos {
      display: flex;
      gap: 24px;
      padding: 8px 16px;
      background: #f1f5f9;
      font-size: 14px;
      flex-wrap: wrap;
    }

    #perfil {
      padding: 8px 16px 16px;
    }

    #perfil svg {
      width: 100%;
      height: 150px;
      display: block;
      background: #fafafa;
      border: 1px solid #ddd;
    }
  </style>
</head>

<body>
  <header>
    <h1>Estación de Alto Campoo · Rutas</h1>
    <form method="get">
      <select name="ruta" onchange="this.form.submit()">
        <?php foreach ($rutas as $id => $n): ?>
          <option value="<?= $h($id) ?>" <?= $id === $sel ? 'selected' : '' ?>><?= $h($n) ?></option>
        <?php endforeach; ?>
      </select>
    </form>
    <a style="color:#9cf" href="gpx/<?= $h(rawurlencode($sel)) ?>.gpx" download>Descargar GPX</a>
  </header>
  <div id="mapa"></div>
  <div id="datos">
    <span>Distancia: <b id="d-dist">–</b></span>
    <span>Desnivel +: <b id="d-pos">–</b></span>
    <span>Desnivel −: <b id="d-neg">–</b></span>
    <span>Altitud máx.: <b id="d-max">–</b></span>
    <span>Altitud mín.: <b id="d-min">–</b></span>
  </div>
  <div id="perfil"><svg id="svg" viewBox="0 0 1000 150" preserveAspectRatio="none"></svg></div>

  <script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
  <script src="https://cdnjs.cloudflare.com/ajax/libs/leaflet-gpx/1.7.0/gpx.min.js"></script>
  <script>
    const url = 'gpx/<?= $h(rawurlencode($sel)) ?>.gpx';
    const mapa = L.map('mapa').setView([43.0, -4.36], 13);

    const mtn = L.tileLayer('https://www.ign.es/wmts/mapa-raster?request=GetTile&service=WMTS&version=1.0.0&layer=MTN&style=default&format=image/jpeg&tilematrixset=GoogleMapsCompatible&TileMatrix={z}&TileRow={y}&TileCol={x}', {
      attribution: '&copy; IGN (CC BY 4.0 scne.es)',
      maxZoom: 17
    }).addTo(mapa);
    const pnoa = L.tileLayer('https://www.ign.es/wmts/pnoa-ma?request=GetTile&service=WMTS&version=1.0.0&layer=OI.OrthoimageCoverage&style=default&format=image/jpeg&tilematrixset=GoogleMapsCompatible&TileMatrix={z}&TileRow={y}&TileCol={x}', {
      attribution: '&copy; IGN PNOA (CC BY 4.0 scne.es)',
      maxZoom: 19
    });
    L.control.layers({
      'Mapa topográfico (MTN)': mtn,
      'Ortofoto (PNOA)': pnoa
    }).addTo(mapa);

    const punto = L.circleMarker([0, 0], {
      radius: 7,
      color: '#fff',
      weight: 2,
      fillColor: '#e11',
      fillOpacity: 1
    });

    new L.GPX(url, {
      async: true,
      polyline_options: {
        color: '#e11d48',
        weight: 4,
        opacity: 0.9
      },
      marker_options: {
        startIconUrl: '',
        endIconUrl: '',
        shadowUrl: '',
        wptIconUrls: {
          '': ''
        }
      }
    }).on('loaded', e => {
      const g = e.target;
      mapa.fitBounds(g.getBounds(), {
        padding: [20, 20]
      });
      document.getElementById('d-dist').textContent = (g.get_distance() / 1000).toFixed(2) + ' km';
      document.getElementById('d-pos').textContent = Math.round(g.get_elevation_gain()) + ' m';
      document.getElementById('d-neg').textContent = Math.round(g.get_elevation_loss()) + ' m';
      document.getElementById('d-max').textContent = Math.round(g.get_elevation_max()) + ' m';
      document.getElementById('d-min').textContent = Math.round(g.get_elevation_min()) + ' m';
      perfil(g);
    }).addTo(mapa);

    // Perfil de altitud en SVG; al pasar el ratón marca el punto en el mapa
    function perfil(g) {
      const data = g.get_elevation_data(); // [km, altitud, texto]
      if (!data.length) return;
      const svg = document.getElementById('svg');
      const W = 1000,
        H = 150,
        P = 10;
      const maxD = data[data.length - 1][0];
      const es = data.map(d => d[1]);
      const lo = Math.min(...es),
        hi = Math.max(...es);
      const x = d => P + d / maxD * (W - 2 * P);
      const y = e => H - P - (e - lo) / ((hi - lo) || 1) * (H - 2 * P);
      const pts = data.map(d => x(d[0]).toFixed(1) + ',' + y(d[1]).toFixed(1));
      svg.innerHTML =
        '<polygon fill="#bfdbfe" stroke="#2563eb" stroke-width="2" vector-effect="non-scaling-stroke" points="' +
        P + ',' + (H - P) + ' ' + pts.join(' ') + ' ' + (W - P) + ',' + (H - P) + '"/>';
      const latlngs = g.getLayers()[0] && g.getLayers()[0].getLatLngs ? g.getLayers()[0].getLatLngs() : [];
      svg.onmousemove = ev => {
        const r = svg.getBoundingClientRect();
        const f = Math.min(1, Math.max(0, (ev.clientX - r.left) / r.width));
        const km = f * maxD;
        let i = data.findIndex(d => d[0] >= km);
        if (i < 0) i = data.length - 1;
        const ll = latlngs[i] || null;
        if (ll) {
          punto.setLatLng(ll).addTo(mapa);
        }
      };
      svg.onmouseleave = () => mapa.removeLayer(punto);
    }
  </script>
</body>

</html>