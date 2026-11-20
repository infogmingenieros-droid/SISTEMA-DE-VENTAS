"""Hora del sistema. Todas las fechas y horas se guardan en UTC."""

from datetime import UTC, datetime


def ahora_utc() -> datetime:
    """Fecha y hora UTC sin zona (formato de las columnas DATETIME de MySQL)."""
    return datetime.now(UTC).replace(tzinfo=None)
