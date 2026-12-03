import csv
import logging
from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from app.core.auth import requerir_permiso
from app.core.permissions import Permiso
from app.services.archivos_comprimidos import csv_desde_zip
from app.services.eic2025_carga import importar_csv_eic2025
from app.core.database import connect

logger = logging.getLogger(__name__)
router = APIRouter(prefix='/api/admin/datos', tags=['Administración - EIC 2025'])

@router.post('/eic-2025', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def subir_eic2025(
    viviendas: UploadFile | None = File(None),
    personas: UploadFile | None = File(None),
    paquete: UploadFile | None = File(None),
    confirmar: bool = Form(False),
):
    if not confirmar:
        raise HTTPException(400, 'Debes confirmar la actualización EIC 2025.')
    try:
        if paquete is not None:
            if viviendas is not None or personas is not None:
                raise ValueError('Selecciona el ZIP o los dos CSV; no ambas modalidades.')
            with csv_desde_zip(paquete, {
                'viviendas': 'Viviendas30.csv', 'personas': 'Personas30.csv',
            }) as csvs:
                return importar_csv_eic2025(csvs['viviendas'], csvs['personas'])
        if viviendas is None or personas is None:
            raise ValueError('Sube eic2025_micro_30_csv.zip o ambos archivos Viviendas.csv y Personas.csv.')
        return importar_csv_eic2025(viviendas, personas)
    except (ValueError, UnicodeError, csv.Error) as exc:
        raise HTTPException(422, str(exc)) from None
    except Exception:
        logger.exception('Error al actualizar EIC 2025')
        raise HTTPException(500, 'No se completó la importación EIC 2025.') from None
    finally:
        for subida in (viviendas, personas, paquete):
            if subida is not None:
                subida.file.close()

@router.delete(
    '/eic-2025',
    dependencies=[Depends(requerir_permiso(Permiso.DATOS_ELIMINAR))]
)
def eliminar_eic2025(confirmar: bool = Query(False)):
    if not confirmar:
        raise HTTPException(
            400,
            'Debes confirmar la eliminación de EIC 2025.'
        )

    with connect() as conexion:
        with conexion.cursor() as cur:
            cur.execute("""
                SELECT id FROM public.conjunto_datos
                WHERE nombre = 'Encuesta Intercensal 2025 - Coatzacoalcos'
                  AND anio_referencia = 2025
                ORDER BY id DESC LIMIT 1 FOR UPDATE
            """)
            conjunto = cur.fetchone()
            cur.execute("""
                DELETE FROM public.indicadores_encuesta
                WHERE fuente = 'EIC 2025' AND anio = 2025 AND cvegeo = '30039'
            """)
            eliminados = cur.rowcount
            disponibilidades = 0
            if conjunto:
                cur.execute("""
                    SELECT COUNT(*) AS total
                    FROM public.resultado_indicador ri
                    JOIN public.indicador_disponibilidad d
                      ON d.id = ri.disponibilidad_id
                    WHERE d.conjunto_datos_id = %s
                """, (conjunto['id'],))
                dependencias = cur.fetchone()['total']
                if dependencias:
                    raise HTTPException(
                        409,
                        'EIC 2025 tiene resultados derivados asociados; no se eliminó el catálogo.'
                    )
                cur.execute("""
                    DELETE FROM public.indicador_disponibilidad
                    WHERE conjunto_datos_id = %s
                """, (conjunto['id'],))
                disponibilidades = cur.rowcount
                cur.execute("DELETE FROM public.conjunto_datos WHERE id = %s", (conjunto['id'],))

    return {
        'mensaje': 'EIC 2025 eliminada correctamente.',
        'registros_eliminados': eliminados,
        'disponibilidades_eliminadas': disponibilidades,
        'catalogo_indicadores_conservado': True,
    }
