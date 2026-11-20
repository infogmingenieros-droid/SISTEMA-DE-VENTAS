"""Crea el primer Administrador del sistema de ventas.

Uso (la clave se pide de forma oculta y nunca se escribe en la línea de comandos):
    uv run python -m app.herramientas.crear_admin --usuario eleazar \
        --correo eleazar@empresa.com --nombre "Eleazar Tamara"

Solo funciona si aún no existe ningún Administrador activo; después, los usuarios se
administran desde la API (`/api/v1/usuarios`). Para automatizar (CI o despliegue) la
clave puede leerse de la variable de entorno ADMIN_CLAVE_INICIAL.
"""

import argparse
import getpass
import os
import sys
from collections.abc import Callable

from sqlalchemy.orm import Session

from app.core.database import SessionLocal
from app.core.errores import ErrorAplicacion
from app.crud.identidad import administradores_activos
from app.seguridad.permisos import Rol
from app.services import usuarios
from app.services.auditoria import Actor

ACTOR_SISTEMA = Actor(id_usuario=None, usuario="sistema:crear_admin")


def _leer_clave(leer: Callable[[str], str]) -> str:
    desde_entorno = os.environ.get("ADMIN_CLAVE_INICIAL")
    if desde_entorno:
        return desde_entorno
    clave = leer("Contraseña del administrador: ")
    if clave != leer("Repita la contraseña: "):
        raise ValueError("Las contraseñas no coinciden.")
    return clave


def crear_administrador(db: Session, *, usuario: str, correo: str, nombre: str, clave: str) -> int:
    if administradores_activos(db):
        raise ValueError("Ya existe un Administrador activo: cree los demás usuarios desde la API.")
    creado = usuarios.crear(
        db,
        ACTOR_SISTEMA,
        usuarios.DatosNuevoUsuario(
            usuario=usuario,
            correo=correo,
            nombre_completo=nombre,
            clave_temporal=clave,
            roles=[Rol.ADMINISTRADOR.value],
            permisos=[],
        ),
        # La clave la eligió la propia persona: no es temporal.
        debe_cambiar_clave=False,
    )
    return creado.id_usuario


def main(argv: list[str] | None = None, leer: Callable[[str], str] = getpass.getpass) -> int:
    parser = argparse.ArgumentParser(description="Crea el primer Administrador.")
    parser.add_argument("--usuario", required=True)
    parser.add_argument("--correo", required=True)
    parser.add_argument("--nombre", required=True)
    args = parser.parse_args(argv)

    try:
        clave = _leer_clave(leer)
        with SessionLocal() as db:
            id_usuario = crear_administrador(
                db, usuario=args.usuario, correo=args.correo, nombre=args.nombre, clave=clave
            )
    except (ValueError, ErrorAplicacion) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    print(f"Administrador creado (id {id_usuario}).")
    return 0


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
