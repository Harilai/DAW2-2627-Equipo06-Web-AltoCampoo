<?php

namespace App\Services;

use InvalidArgumentException;

/**
 * Analiza un fichero GPX y calcula los datos derivados de una ruta.
 * Se usa una sola vez, al dar de alta o editar la ruta.
 *
 * Uso (en el controlador, al guardar la ruta):
 *   $xml   = file_get_contents($request->file('gpx')->getRealPath());
 *   $datos = (new GpxService())->analizar($xml, (int) $request->tipo_ruta_id);
 *   Ruta::create([...$camposDelFormulario, 'gpx' => $xml, ...$datos]);
 */
class GpxService
{
    /** Tamaño máximo aceptado (bytes). */
    public const TAMANO_MAXIMO = 2 * 1024 * 1024;

    /** Umbral (m) para filtrar el ruido de altitud del GPS al calcular el desnivel. */
    private const UMBRAL_ALTITUD_M = 3;

    /**
     * Ritmo por tipo de ruta (id de la tabla tipos_ruta).
     * kmh: velocidad en llano. min_por_100m: minutos extra por cada 100 m de subida.
     * Valores de partida: ajustar con la estación.
     */
    private const RITMO = [
        1 => ['kmh' => 4,  'min_por_100m' => 10], // a pie
        2 => ['kmh' => 6,  'min_por_100m' => 5],  // a caballo
        3 => ['kmh' => 12, 'min_por_100m' => 6],  // en bici
    ];

    /**
     * @return array{distancia_m:int, desnivel_positivo_m:int, altitud_min_m:?int,
     *               altitud_max_m:?int, duracion_estimada_min:int,
     *               latitud_inicio:float, longitud_inicio:float}
     * @throws InvalidArgumentException si el GPX no es válido
     */
    public function analizar(string $xml, int $tipoRutaId): array
    {
        if (strlen($xml) > self::TAMANO_MAXIMO) {
            throw new InvalidArgumentException('El fichero GPX es demasiado grande');
        }
        if (!isset(self::RITMO[$tipoRutaId])) {
            throw new InvalidArgumentException('Tipo de ruta desconocido');
        }

        // LIBXML_NONET: el XML no puede pedir recursos externos
        $previo = libxml_use_internal_errors(true);
        $doc = simplexml_load_string($xml, options: LIBXML_NONET);
        libxml_use_internal_errors($previo);

        // local-name() funciona tanto con GPX 1.0 como con 1.1
        $nodos = $doc ? $doc->xpath("//*[local-name()='trkpt']") : [];
        if (!$nodos || count($nodos) < 2) {
            throw new InvalidArgumentException('El GPX no contiene un recorrido válido');
        }

        $distancia = 0.0;
        $subida    = 0.0;
        $min = null;
        $max = null;
        $referencia = null;
        $anterior   = null;

        foreach ($nodos as $n) {
            $lat = (float) $n['lat'];
            $lon = (float) $n['lon'];
            $ele = isset($n->ele) ? (float) $n->ele : null;

            if ($anterior !== null) {
                $distancia += $this->haversine($anterior[0], $anterior[1], $lat, $lon);
            }
            $anterior = [$lat, $lon];

            if ($ele === null) {
                continue;
            }
            $min = $min === null ? $ele : min($min, $ele);
            $max = $max === null ? $ele : max($max, $ele);

            if ($referencia === null) {
                $referencia = $ele;
            } elseif ($ele - $referencia >= self::UMBRAL_ALTITUD_M) {
                $subida += $ele - $referencia;   // subida real
                $referencia = $ele;
            } elseif ($referencia - $ele >= self::UMBRAL_ALTITUD_M) {
                $referencia = $ele;              // bajada: solo se actualiza la referencia
            }
        }

        $ritmo   = self::RITMO[$tipoRutaId];
        $minutos = ($distancia / 1000) / $ritmo['kmh'] * 60
            + ($subida / 100) * $ritmo['min_por_100m'];

        return [
            'distancia_m'           => (int) round($distancia),
            'desnivel_positivo_m'   => (int) round($subida),
            'altitud_min_m'         => $min === null ? null : (int) round($min),
            'altitud_max_m'         => $max === null ? null : (int) round($max),
            'duracion_estimada_min' => (int) round($minutos),
            'latitud_inicio'        => (float) $nodos[0]['lat'],
            'longitud_inicio'       => (float) $nodos[0]['lon'],
        ];
    }

    /** Distancia en metros entre dos coordenadas (fórmula de Haversine). */
    private function haversine(float $lat1, float $lon1, float $lat2, float $lon2): float
    {
        $radioTierra = 6371000;
        $a = sin(deg2rad($lat2 - $lat1) / 2) ** 2
            + cos(deg2rad($lat1)) * cos(deg2rad($lat2)) * sin(deg2rad($lon2 - $lon1) / 2) ** 2;

        return 2 * $radioTierra * asin(sqrt($a));
    }
}
