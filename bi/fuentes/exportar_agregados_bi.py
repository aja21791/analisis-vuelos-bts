"""Exportación BI de las vistas materializadas de BTS 2016. Solo PostgreSQL local."""
import argparse
import csv
import hashlib
import json
import shutil
import tempfile
from datetime import datetime, timezone
from pathlib import Path

import psycopg
from psycopg import sql
from dotenv import dotenv_values

ROOT = Path(__file__).resolve().parents[2]
MAX_BYTES = 95_000_000  # margen frente al limite documentado de 100 MB por dataset
FUENTES = {
    "mv_bi_indicadores": "indicadores_2016.csv",
    "mv_bi_retrasos": "retrasos_2016.csv",
    "mv_bi_patrones": "patrones_2016.csv",
}

def conexion():
    cfg = dotenv_values(ROOT / ".env")
    return psycopg.connect(host="127.0.0.1", port=int(cfg.get("POSTGRES_PORT") or 5432),
                           dbname=cfg["POSTGRES_DB"], user=cfg["POSTGRES_USER"],
                           password=cfg["POSTGRES_PASSWORD"], connect_timeout=15)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--version", default="v1", help="Nombre de version alfanumerico, sin sobrescritura")
    args = parser.parse_args()
    if not args.version.isascii() or not args.version.isalnum():
        raise ValueError("Version: solo letras y numeros ASCII")
    base = ROOT / "datos/procesados/entrega_bi"
    base.mkdir(parents=True, exist_ok=True)
    destino = base / f"csv_{args.version}"
    if destino.exists():
        raise FileExistsError(f"Ya existe {destino}. Use otra version.")
    temporal = Path(tempfile.mkdtemp(prefix="bi_temporal_", dir=base))
    reporte = {"periodo": "2016", "generado_utc": datetime.now(timezone.utc).isoformat(),
               "max_bytes_por_fuente": MAX_BYTES, "fuentes": [], "estado": "pendiente"}
    try:
        with conexion() as conn, conn.cursor() as cur:
            cur.execute("SET TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY")
            cur.execute("SET LOCAL work_mem = '64MB'")
            conn.add_notice_handler(lambda d: print(d.message_primary, flush=True))
            cur.execute((ROOT / "sql/validaciones/04_validar_vistas_bi.sql").read_text(encoding="utf-8"))
            cur.execute((ROOT / "sql/validaciones/05_resumen_kpis_bi.sql").read_text(encoding="utf-8"))
            reporte["kpis"] = dict(zip([c.name for c in cur.description], cur.fetchone()))
            print("KPIs:", json.dumps(reporte["kpis"], default=str, ensure_ascii=False))
            for vista, nombre in FUENTES.items():
                identificador = sql.Identifier("public", vista)
                cur.execute(sql.SQL("SELECT COUNT(*) FROM {}").format(identificador))
                esperado = cur.fetchone()[0]
                cur.execute(sql.SQL("SELECT * FROM {} LIMIT 0").format(identificador))
                cabecera = [c.name for c in cur.description]
                comando = sql.SQL("COPY (SELECT * FROM {}) TO STDOUT WITH (FORMAT CSV, HEADER TRUE, ENCODING 'UTF8')").format(identificador)
                archivo = temporal / nombre
                digest = hashlib.sha256()
                with archivo.open("wb") as out, cur.copy(comando) as copia:
                    for bloque in copia:
                        out.write(bloque)
                        digest.update(bloque)
                # El lector CSV respeta comillas, comas y saltos internos.
                with archivo.open(encoding="utf-8", newline="") as f:
                    lector = csv.reader(f)
                    if next(lector) != cabecera:
                        raise RuntimeError(f"Cabecera incompatible: {nombre}")
                    filas = 0
                    for fila in lector:
                        if len(fila) != len(cabecera):
                            raise RuntimeError(f"Ancho incompatible: {nombre}")
                        if any("\n" in valor or "\r" in valor for valor in fila):
                            raise RuntimeError(f"Salto de linea interno no admitido por Looker Studio: {nombre}")
                        filas += 1
                tamano = archivo.stat().st_size
                print(f"{nombre}: {filas:,}/{esperado:,} filas; {tamano:,} bytes", flush=True)
                if filas != esperado or filas == 0:
                    raise RuntimeError(f"Conteo incorrecto: {nombre}")
                reporte["fuentes"].append({"vista": vista, "archivo": nombre, "filas": filas,
                    "columnas": len(cabecera), "bytes": tamano, "sha256": digest.hexdigest(),
                    "limite_correcto": tamano <= MAX_BYTES})
        if not all(f["limite_correcto"] for f in reporte["fuentes"]):
            raise RuntimeError("Una fuente supera 95 MB. No se publico ninguna; revisar granularidad sin perder filtros.")
        reporte["estado"] = "validado_localmente"
        (temporal / "manifest.json").write_text(json.dumps(reporte, ensure_ascii=False, indent=2, default=str)+"\n", encoding="utf-8")
        temporal.rename(destino)
        print(f"EXPORTACIONES BI VALIDADAS: {destino}", flush=True)
    except BaseException:
        print("Exportacion no publicada. Se eliminan solo los archivos temporales de esta ejecucion.", flush=True)
        shutil.rmtree(temporal, ignore_errors=True)
        raise

if __name__ == "__main__":
    main()
