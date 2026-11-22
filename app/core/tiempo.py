"""Hora del sistema. Todas las fechas y horas se guardan en UTC."""

from datetime import UTC, date, datetime, timedelta, timezone

# Perú usa UTC-5 todo el año (sin horario de verano desde 1994). Se usa un desfase fijo
# para no depender de la base de zonas horarias del sistema operativo (ausente en Windows).
ZONA_PERU = timezone(timedelta(hours=-5), name="America/Lima")


def hoy_peru() -> date:
    """Fecha calendario en Perú: la que corresponde a una emisión hecha "hoy"."""
    return datetime.now(ZONA_PERU).date()


def ahora_utc() -> datetime:
    """Fecha y hora UTC sin zona (formato de las columnas DATETIME de MySQL)."""
    return datetime.now(UTC).replace(tzinfo=None)
