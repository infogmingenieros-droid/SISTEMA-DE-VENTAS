import pytest

from app.herramientas.sql import sentencias_sql
from tests.soporte.esquema import RUTA_ESQUEMA, recrear_base_pruebas


def test_divide_respetando_delimitadores_y_quita_definer() -> None:
    sql = """
-- comentario
CREATE TABLE a (id int);
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER t BEFORE INSERT ON a
FOR EACH ROW BEGIN
    SET NEW.id = 1;
END */;;
DELIMITER ;
INSERT INTO a VALUES (1);
"""
    sentencias = list(sentencias_sql(sql))

    assert len(sentencias) == 3
    assert sentencias[0] == "CREATE TABLE a (id int)"
    assert "SET NEW.id = 1;" in sentencias[1]
    assert "DEFINER" not in sentencias[1]
    assert sentencias[2] == "INSERT INTO a VALUES (1)"


def test_el_esquema_de_referencia_se_interpreta_completo() -> None:
    sentencias = list(sentencias_sql(RUTA_ESQUEMA.read_text(encoding="utf-8")))
    texto = "\n".join(sentencias)

    assert texto.count("CREATE TABLE") >= 84
    assert "TRIGGER `trg_pagosfactura_bi_validar`" in texto
    assert "DEFINER=" not in texto


@pytest.mark.parametrize(
    ("host", "nombre"),
    [("mysql-x.aivencloud.com", "gm_test"), ("127.0.0.1", "gmingenieros")],
)
def test_solo_crea_bases_de_prueba_locales(host: str, nombre: str) -> None:
    with pytest.raises(RuntimeError):
        recrear_base_pruebas(host=host, puerto=3306, usuario="u", clave="c", nombre_bd=nombre)
