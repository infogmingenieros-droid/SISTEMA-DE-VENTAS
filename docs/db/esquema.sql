-- MySQL dump 10.13  Distrib 8.4.13, for Linux (x86_64)
--
-- Host: localhost    Database: gmingenieros
-- ------------------------------------------------------
-- Server version	8.4.13

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8mb4 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Table structure for table `actividadeseconomicas`
--

DROP TABLE IF EXISTS `actividadeseconomicas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `actividadeseconomicas` (
  `codigo` varchar(4) NOT NULL,
  `descripcion` varchar(250) NOT NULL,
  PRIMARY KEY (`codigo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `almacenes`
--

DROP TABLE IF EXISTS `almacenes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `almacenes` (
  `idalmacen` int NOT NULL,
  `descripcion` varchar(200) DEFAULT NULL,
  PRIMARY KEY (`idalmacen`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `almacenxarticulo`
--

DROP TABLE IF EXISTS `almacenxarticulo`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `almacenxarticulo` (
  `idalmacen` int NOT NULL,
  `idarticulo` int NOT NULL,
  `anio` varchar(45) NOT NULL,
  `mes` varchar(45) NOT NULL,
  `cantidad` decimal(10,2) DEFAULT NULL,
  `movimiento` varchar(45) DEFAULT NULL,
  PRIMARY KEY (`idarticulo`,`anio`,`mes`,`idalmacen`),
  KEY `fk_idarticulo_idx` (`idarticulo`) /*!80000 INVISIBLE */,
  CONSTRAINT `fk_idarticulo_articulos` FOREIGN KEY (`idarticulo`) REFERENCES `articulos` (`IdArticulo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `areas`
--

DROP TABLE IF EXISTS `areas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `areas` (
  `IdArea` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdArea`)
) ENGINE=InnoDB AUTO_INCREMENT=15 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `articuloconsolidado`
--

DROP TABLE IF EXISTS `articuloconsolidado`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `articuloconsolidado` (
  `idarticuloconsolidado` int NOT NULL,
  `descripcion` varchar(200) DEFAULT NULL,
  `cantidad` decimal(10,2) DEFAULT NULL,
  PRIMARY KEY (`idarticuloconsolidado`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `articulos`
--

DROP TABLE IF EXISTS `articulos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `articulos` (
  `IdArticulo` int NOT NULL AUTO_INCREMENT,
  `IdCategoria` int DEFAULT NULL,
  `IdMarca` int DEFAULT NULL,
  `caracteristicas` varchar(400) DEFAULT NULL,
  `descripcion` varchar(400) DEFAULT NULL,
  `cantidad` decimal(10,2) DEFAULT NULL,
  `IdTipoUnidad` int DEFAULT NULL,
  `valorunidad` varchar(200) DEFAULT NULL,
  PRIMARY KEY (`IdArticulo`),
  KEY `IdCategoria` (`IdCategoria`),
  KEY `IdMarca` (`IdMarca`),
  CONSTRAINT `articulos_ibfk_1` FOREIGN KEY (`IdCategoria`) REFERENCES `categorias` (`IdCategoria`),
  CONSTRAINT `articulos_ibfk_2` FOREIGN KEY (`IdMarca`) REFERENCES `marcas` (`IdMarca`)
) ENGINE=InnoDB AUTO_INCREMENT=115 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `asistencias`
--

DROP TABLE IF EXISTS `asistencias`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `asistencias` (
  `IdAsistencia` int NOT NULL AUTO_INCREMENT,
  `Dni` char(8) DEFAULT NULL,
  `Fecha` date DEFAULT NULL,
  `Hora` time DEFAULT NULL,
  `Procesado` char(1) DEFAULT NULL,
  PRIMARY KEY (`IdAsistencia`)
) ENGINE=InnoDB AUTO_INCREMENT=2163 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `bancos`
--

DROP TABLE IF EXISTS `bancos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `bancos` (
  `IdBanco` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(50) NOT NULL,
  PRIMARY KEY (`IdBanco`),
  UNIQUE KEY `uq_bancos_descripcion` (`descripcion`)
) ENGINE=InnoDB AUTO_INCREMENT=10 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `bkproyectoxobjetoestudio`
--

DROP TABLE IF EXISTS `bkproyectoxobjetoestudio`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `bkproyectoxobjetoestudio` (
  `IdProyectoxObjectoEstudio` int NOT NULL DEFAULT '0',
  `IdProyecto` int NOT NULL,
  `IdObjetoEstudio` int NOT NULL,
  `Estado` varchar(1) DEFAULT NULL,
  PRIMARY KEY (`IdProyectoxObjectoEstudio`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `cabeceracomprobante`
--

DROP TABLE IF EXISTS `cabeceracomprobante`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `cabeceracomprobante` (
  `IdCabeceraComprobante` int NOT NULL AUTO_INCREMENT,
  `IdProveedor` int DEFAULT NULL,
  `IdTipoDocumento` int DEFAULT NULL,
  `NumeroComprobante` varchar(20) DEFAULT NULL,
  `FechaEmision` varchar(10) DEFAULT NULL,
  `FechaVencimiento` varchar(10) DEFAULT NULL,
  `SubTotal` decimal(18,2) DEFAULT NULL,
  `Igv` decimal(18,2) DEFAULT NULL,
  `Total` decimal(18,2) DEFAULT NULL,
  PRIMARY KEY (`IdCabeceraComprobante`),
  KEY `IdProveedor` (`IdProveedor`),
  KEY `IdTipoDocumento` (`IdTipoDocumento`),
  CONSTRAINT `cabeceracomprobante_ibfk_1` FOREIGN KEY (`IdProveedor`) REFERENCES `proveedores` (`IdProveedor`),
  CONSTRAINT `cabeceracomprobante_ibfk_2` FOREIGN KEY (`IdTipoDocumento`) REFERENCES `tiposdocumentos` (`IdTipoDocumento`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `cajachica`
--

DROP TABLE IF EXISTS `cajachica`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `cajachica` (
  `IdCajaChica` int NOT NULL AUTO_INCREMENT,
  `IdTransferenciaBancaria` int DEFAULT NULL,
  `Fecha` date DEFAULT NULL,
  `Descripcion` varchar(100) DEFAULT NULL,
  `Entrada` varchar(100) DEFAULT NULL,
  `Salida` varchar(100) DEFAULT NULL,
  `Saldo` decimal(18,2) DEFAULT NULL,
  PRIMARY KEY (`IdCajaChica`),
  KEY `IdTransferenciaBancaria` (`IdTransferenciaBancaria`),
  CONSTRAINT `cajachica_ibfk_1` FOREIGN KEY (`IdTransferenciaBancaria`) REFERENCES `transferenciasbancarias` (`IdTransferenciaBancaria`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `cargos`
--

DROP TABLE IF EXISTS `cargos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `cargos` (
  `IdCargo` int NOT NULL AUTO_INCREMENT,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdCargo`)
) ENGINE=InnoDB AUTO_INCREMENT=37 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `carreras`
--

DROP TABLE IF EXISTS `carreras`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `carreras` (
  `IdCarrera` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdCarrera`)
) ENGINE=InnoDB AUTO_INCREMENT=60 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `categorias`
--

DROP TABLE IF EXISTS `categorias`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `categorias` (
  `IdCategoria` int NOT NULL AUTO_INCREMENT,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdCategoria`)
) ENGINE=InnoDB AUTO_INCREMENT=23 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `clientes`
--

DROP TABLE IF EXISTS `clientes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `clientes` (
  `IdCliente` int NOT NULL AUTO_INCREMENT,
  `NombreEmpresa` varchar(100) DEFAULT NULL,
  `proyecto` varchar(16000) DEFAULT NULL,
  `TipoCliente` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdCliente`)
) ENGINE=InnoDB AUTO_INCREMENT=30 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `comprobanteconceptos`
--

DROP TABLE IF EXISTS `comprobanteconceptos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `comprobanteconceptos` (
  `IdComprobanteConcepto` int NOT NULL AUTO_INCREMENT,
  `IdComprobante` int NOT NULL,
  `OrdenDetalle` smallint unsigned NOT NULL,
  `ClasificacionServicio` varchar(150) DEFAULT NULL,
  `Descripcion` varchar(2000) NOT NULL,
  `Cantidad` decimal(18,6) DEFAULT NULL,
  `UnidadMedida` varchar(10) DEFAULT NULL,
  `ValorUnitario` decimal(18,6) DEFAULT NULL,
  `Importe` decimal(18,2) GENERATED ALWAYS AS (round((`Cantidad` * `ValorUnitario`),2)) STORED,
  PRIMARY KEY (`IdComprobanteConcepto`),
  UNIQUE KEY `uq_comprobante_orden` (`IdComprobante`,`OrdenDetalle`),
  KEY `idx_concepto_comprobante` (`IdComprobante`),
  CONSTRAINT `fk_concepto_comprobante` FOREIGN KEY (`IdComprobante`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_detalle_cantidad` CHECK (((`Cantidad` is null) or (`Cantidad` > 0))),
  CONSTRAINT `chk_detalle_orden` CHECK ((`OrdenDetalle` > 0)),
  CONSTRAINT `chk_detalle_valor_unitario` CHECK (((`ValorUnitario` is null) or (`ValorUnitario` >= 0)))
) ENGINE=InnoDB AUTO_INCREMENT=512 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `comprobantespago`
--

DROP TABLE IF EXISTS `comprobantespago`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `comprobantespago` (
  `IdComprobante` int NOT NULL AUTO_INCREMENT,
  `IdEmpresaEmisora` int DEFAULT NULL,
  `IdContratante` int NOT NULL,
  `IdDireccion` int DEFAULT NULL,
  `IdProyecto` int DEFAULT NULL,
  `IdTipoComprobante` int NOT NULL,
  `IdContratoProyecto` int DEFAULT NULL,
  `Serie` varchar(10) NOT NULL,
  `Correlativo` varchar(20) NOT NULL,
  `FechaEmision` date NOT NULL,
  `HoraEmision` time DEFAULT NULL,
  `ValorVenta` decimal(18,2) NOT NULL,
  `TasaIGV` decimal(5,2) NOT NULL DEFAULT '18.00',
  `IGV` decimal(18,2) GENERATED ALWAYS AS (round(((`ValorVenta` * `TasaIGV`) / 100),2)) STORED,
  `Total` decimal(18,2) GENERATED ALWAYS AS (round((`ValorVenta` + round(((`ValorVenta` * `TasaIGV`) / 100),2)),2)) STORED,
  `Moneda` char(3) NOT NULL DEFAULT 'PEN',
  `TipoCambio` decimal(10,4) DEFAULT NULL,
  `CondicionPago` varchar(10) DEFAULT NULL,
  `Observacion` varchar(1000) DEFAULT NULL,
  `HipervinculoComprobante` varchar(1000) DEFAULT NULL,
  PRIMARY KEY (`IdComprobante`),
  UNIQUE KEY `uk_tipo_serie_correlativo` (`IdTipoComprobante`,`Serie`,`Correlativo`),
  KEY `IdProyecto` (`IdProyecto`),
  KEY `idx_comprobante_contratante_proyecto` (`IdContratante`,`IdProyecto`),
  KEY `idx_comprobante_contratante_direccion` (`IdContratante`,`IdDireccion`),
  KEY `idx_comprobante_contrato_empresa_proyecto` (`IdContratoProyecto`,`IdContratante`,`IdProyecto`),
  KEY `idx_comprobante_empresaemisora` (`IdEmpresaEmisora`),
  KEY `fk_comprobante_moneda` (`Moneda`),
  CONSTRAINT `comprobantespago_ibfk_1` FOREIGN KEY (`IdContratante`) REFERENCES `contratantes` (`IdContratante`),
  CONSTRAINT `comprobantespago_ibfk_3` FOREIGN KEY (`IdTipoComprobante`) REFERENCES `tiposcomprobante` (`IdTipoComprobante`),
  CONSTRAINT `fk_comprobante_contratante_direccion` FOREIGN KEY (`IdContratante`, `IdDireccion`) REFERENCES `contratantedirecciones` (`IdContratante`, `IdDireccion`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_comprobante_contratante_proyecto` FOREIGN KEY (`IdContratante`, `IdProyecto`) REFERENCES `proyectoxcontratante` (`IdContratante`, `IdProyecto`) ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT `fk_comprobante_contrato_misma_relacion` FOREIGN KEY (`IdContratoProyecto`, `IdContratante`, `IdProyecto`) REFERENCES `contratosdeproyectos` (`IdContratoProyecto`, `IdContratante1`, `IdProyecto`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_comprobante_empresaemisora` FOREIGN KEY (`IdEmpresaEmisora`) REFERENCES `empresaemisora` (`IdEmpresaEmisora`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_comprobante_moneda` FOREIGN KEY (`Moneda`) REFERENCES `monedas` (`CodigoMoneda`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_comprobante_condicion_pago` CHECK (((`CondicionPago` is null) or (`CondicionPago` in (_utf8mb4'CONTADO',_utf8mb4'CREDITO')))),
  CONSTRAINT `chk_comprobante_tasaigv` CHECK (((`TasaIGV` >= 0) and (`TasaIGV` <= 100))),
  CONSTRAINT `chk_comprobante_tipocambio` CHECK (((`TipoCambio` is null) or (`TipoCambio` > 0))),
  CONSTRAINT `chk_comprobante_valorventa` CHECK ((`ValorVenta` >= 0))
) ENGINE=InnoDB AUTO_INCREMENT=782 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_comprobantespago_bi_validar_contrato` BEFORE INSERT ON `comprobantespago` FOR EACH ROW BEGIN
    DECLARE vCodigoSunat VARCHAR(10) DEFAULT NULL;

    IF NEW.IdContratoProyecto IS NOT NULL THEN

        IF NEW.IdProyecto IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Un comprobante con contrato debe tener proyecto';
        END IF;

        SELECT MAX(CodigoSunat)
          INTO vCodigoSunat
          FROM tiposcomprobante
         WHERE IdTipoComprobante = NEW.IdTipoComprobante;

        IF vCodigoSunat IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'El tipo de comprobante indicado no existe';
        END IF;

        IF vCodigoSunat <> '01' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Solo una FACTURA codigo SUNAT 01 puede asociarse a un contrato';
        END IF;

    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_comprobantespago_bu_validar_contrato` BEFORE UPDATE ON `comprobantespago` FOR EACH ROW BEGIN
    DECLARE vCodigoSunat VARCHAR(10) DEFAULT NULL;

    IF NEW.IdContratoProyecto IS NOT NULL THEN

        IF NEW.IdProyecto IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Un comprobante con contrato debe tener proyecto';
        END IF;

        SELECT MAX(CodigoSunat)
          INTO vCodigoSunat
          FROM tiposcomprobante
         WHERE IdTipoComprobante = NEW.IdTipoComprobante;

        IF vCodigoSunat IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'El tipo de comprobante indicado no existe';
        END IF;

        IF vCodigoSunat <> '01' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Solo una FACTURA codigo SUNAT 01 puede asociarse a un contrato';
        END IF;

    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `comprobantesrelacionados`
--

DROP TABLE IF EXISTS `comprobantesrelacionados`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `comprobantesrelacionados` (
  `IdRelacion` bigint NOT NULL AUTO_INCREMENT,
  `IdComprobanteOrigen` int NOT NULL,
  `IdComprobanteRelacionado` int NOT NULL,
  `TipoRelacion` varchar(40) NOT NULL COMMENT 'REGULARIZACION_OPERACION, COMPLEMENTO, CONTINUIDAD, OTRO',
  `AfectaSaldo` tinyint(1) NOT NULL DEFAULT '0',
  `Observacion` varchar(1000) DEFAULT NULL,
  PRIMARY KEY (`IdRelacion`),
  UNIQUE KEY `uq_comprobantes_relacionados` (`IdComprobanteOrigen`,`IdComprobanteRelacionado`,`TipoRelacion`),
  KEY `idx_comprobante_rel_origen` (`IdComprobanteOrigen`),
  KEY `idx_comprobante_rel_relacionado` (`IdComprobanteRelacionado`),
  CONSTRAINT `fk_comprobante_rel_origen` FOREIGN KEY (`IdComprobanteOrigen`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_comprobante_rel_relacionado` FOREIGN KEY (`IdComprobanteRelacionado`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_comprobantes_rel_afecta` CHECK ((`AfectaSaldo` in (0,1))),
  CONSTRAINT `chk_comprobantes_rel_no_self` CHECK ((`IdComprobanteOrigen` <> `IdComprobanteRelacionado`)),
  CONSTRAINT `chk_comprobantes_rel_tipo` CHECK ((`TipoRelacion` in (_utf8mb4'REGULARIZACION_OPERACION',_utf8mb4'COMPLEMENTO',_utf8mb4'CONTINUIDAD',_utf8mb4'OTRO')))
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `comunicaciones`
--

DROP TABLE IF EXISTS `comunicaciones`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `comunicaciones` (
  `IdComunicacion` int NOT NULL AUTO_INCREMENT,
  `IdPeriodo` int DEFAULT NULL,
  `NombreProyecto` varchar(100) DEFAULT NULL,
  `Tipo` varchar(50) DEFAULT NULL,
  `CodDoc` varchar(100) DEFAULT NULL,
  `Origen` varchar(100) DEFAULT NULL,
  `Destino` varchar(100) DEFAULT NULL,
  `Flujo` varchar(50) DEFAULT NULL,
  `Asunto` mediumtext,
  `Fecha` date DEFAULT NULL,
  `CodDocRespuesta` varchar(100) DEFAULT NULL,
  `estado` varchar(50) DEFAULT NULL,
  `Enlace` varchar(200) DEFAULT NULL,
  PRIMARY KEY (`IdComunicacion`),
  KEY `IdPeriodo` (`IdPeriodo`),
  CONSTRAINT `comunicaciones_ibfk_1` FOREIGN KEY (`IdPeriodo`) REFERENCES `periodos` (`IdPeriodo`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contacto_universidad`
--

DROP TABLE IF EXISTS `contacto_universidad`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contacto_universidad` (
  `id_contacto` int NOT NULL AUTO_INCREMENT,
  `id_universidad` int NOT NULL,
  `telefono_celular` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`id_contacto`),
  KEY `fk_contacto_universidad` (`id_universidad`),
  CONSTRAINT `fk_contacto_universidad` FOREIGN KEY (`id_universidad`) REFERENCES `universidad` (`id_universidad`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=173 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contactos`
--

DROP TABLE IF EXISTS `contactos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contactos` (
  `IdContacto` int NOT NULL AUTO_INCREMENT,
  `Nombre` varchar(100) DEFAULT NULL,
  `FechaNacimiento` varchar(10) DEFAULT NULL,
  `PersonasRelacionadas` varchar(100) DEFAULT NULL,
  `Empresa` varchar(100) DEFAULT NULL,
  `Cuentas` varchar(100) DEFAULT NULL,
  `Clave` varchar(100) DEFAULT NULL,
  `Cargo` varchar(100) DEFAULT NULL,
  `Correo` varchar(100) DEFAULT NULL,
  `Telefono` char(9) DEFAULT NULL,
  `Departamento` varchar(100) DEFAULT NULL,
  `Direccion` varchar(100) DEFAULT NULL,
  `Notas` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdContacto`)
) ENGINE=InnoDB AUTO_INCREMENT=38 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contratantedirecciones`
--

DROP TABLE IF EXISTS `contratantedirecciones`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contratantedirecciones` (
  `IdDireccion` int NOT NULL AUTO_INCREMENT,
  `IdContratante` int NOT NULL,
  `Direccion` varchar(300) NOT NULL,
  `EsPrincipal` tinyint(1) DEFAULT '0',
  PRIMARY KEY (`IdDireccion`),
  UNIQUE KEY `uq_contratantedirecciones_empresa_direccion` (`IdContratante`,`Direccion`),
  UNIQUE KEY `uq_contratantedirecciones_contratante_iddireccion` (`IdContratante`,`IdDireccion`),
  KEY `IdContratante` (`IdContratante`),
  CONSTRAINT `fk_contratantedirecciones_contratante` FOREIGN KEY (`IdContratante`) REFERENCES `contratantes` (`IdContratante`) ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=129 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contratantes`
--

DROP TABLE IF EXISTS `contratantes`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contratantes` (
  `IdContratante` int NOT NULL AUTO_INCREMENT,
  `NombreEmpresa` varchar(200) NOT NULL,
  `Tipo` varchar(10) DEFAULT NULL,
  `NroDocumento` varchar(20) DEFAULT NULL,
  PRIMARY KEY (`IdContratante`),
  UNIQUE KEY `uq_contratantes_nrodocumento` (`NroDocumento`)
) ENGINE=InnoDB AUTO_INCREMENT=131 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contratodocumentos`
--

DROP TABLE IF EXISTS `contratodocumentos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contratodocumentos` (
  `IdContratoDocumento` int NOT NULL AUTO_INCREMENT,
  `IdContratoProyecto` int NOT NULL,
  `TipoDocumento` varchar(20) NOT NULL COMMENT 'INSTRUMENTO, CONSTANCIA, EXPEDIENTE, OTRO',
  `NumeroDocumento` varchar(150) DEFAULT NULL,
  `FechaDocumento` date DEFAULT NULL,
  `Hipervinculo` varchar(1000) DEFAULT NULL,
  `Observacion` varchar(500) DEFAULT NULL,
  `Estado` char(1) NOT NULL DEFAULT 'A',
  `FechaRegistro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`IdContratoDocumento`),
  KEY `idx_contratodocumentos_contrato` (`IdContratoProyecto`),
  KEY `idx_contratodocumentos_tipo` (`TipoDocumento`),
  CONSTRAINT `fk_contratodocumentos_contrato` FOREIGN KEY (`IdContratoProyecto`) REFERENCES `contratosdeproyectos` (`IdContratoProyecto`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_contratodocumentos_contenido` CHECK (((`NumeroDocumento` is not null) or (`FechaDocumento` is not null) or (`Hipervinculo` is not null) or (`Observacion` is not null))),
  CONSTRAINT `chk_contratodocumentos_estado` CHECK ((`Estado` in (_utf8mb4'A',_utf8mb4'I'))),
  CONSTRAINT `chk_contratodocumentos_tipo` CHECK ((`TipoDocumento` in (_utf8mb4'INSTRUMENTO',_utf8mb4'CONSTANCIA',_utf8mb4'EXPEDIENTE',_utf8mb4'OTRO')))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contratos`
--

DROP TABLE IF EXISTS `contratos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contratos` (
  `IdContrato` int NOT NULL AUTO_INCREMENT,
  `FechaInicio` date DEFAULT NULL,
  `DisponibilidadHorario` varchar(100) DEFAULT NULL,
  `DisponibilidadViaje` char(1) DEFAULT NULL,
  `Experiencia` char(1) DEFAULT NULL,
  `FechaFin` date DEFAULT NULL,
  `IdEmpleado` int DEFAULT NULL,
  PRIMARY KEY (`IdContrato`),
  KEY `IdEmpleado` (`IdEmpleado`),
  CONSTRAINT `contratos_ibfk_1` FOREIGN KEY (`IdEmpleado`) REFERENCES `empleados` (`IdEmpleado`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `contratosdeproyectos`
--

DROP TABLE IF EXISTS `contratosdeproyectos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `contratosdeproyectos` (
  `IdContratoProyecto` int NOT NULL AUTO_INCREMENT,
  `IdProyecto` int NOT NULL,
  `NroDocumentoProyecto` varchar(150) DEFAULT NULL COMMENT 'Numero/codigo del contrato, adenda o modificatoria',
  `IdContratante1` int NOT NULL,
  `FechaInicio` date DEFAULT NULL,
  `FechaFin` date DEFAULT NULL,
  `ImporteTotal` decimal(18,2) DEFAULT NULL COMMENT 'Importe contractual total segun documento fuente',
  `Moneda` char(3) NOT NULL DEFAULT 'PEN' COMMENT 'PEN o USD',
  `Estado` char(1) NOT NULL DEFAULT 'A' COMMENT 'A=Activo, I=Inactivo',
  `Observacion` varchar(500) DEFAULT NULL,
  `IdContratoPadre` int DEFAULT NULL,
  `TipoContrato` varchar(20) NOT NULL DEFAULT 'PRINCIPAL' COMMENT 'PRINCIPAL, ADENDA, MODIFICATORIA',
  `FechaRegistro` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `FechaActualizacion` datetime NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`IdContratoProyecto`),
  UNIQUE KEY `uq_contrato_id_empresa_proyecto` (`IdContratoProyecto`,`IdContratante1`,`IdProyecto`),
  UNIQUE KEY `uq_contrato_empresa_proyecto_numero` (`IdContratante1`,`IdProyecto`,`NroDocumentoProyecto`),
  KEY `IdProyecto` (`IdProyecto`),
  KEY `IdContratante1` (`IdContratante1`),
  KEY `IdContratoPadre` (`IdContratoPadre`),
  KEY `idx_contrato_empresa_proyecto` (`IdContratante1`,`IdProyecto`),
  KEY `idx_contrato_padre_empresa_proyecto` (`IdContratoPadre`,`IdContratante1`,`IdProyecto`),
  CONSTRAINT `fk_contrato_empresa_proyecto` FOREIGN KEY (`IdContratante1`, `IdProyecto`) REFERENCES `proyectoxcontratante` (`IdContratante`, `IdProyecto`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_contrato_padre_misma_relacion` FOREIGN KEY (`IdContratoPadre`, `IdContratante1`, `IdProyecto`) REFERENCES `contratosdeproyectos` (`IdContratoProyecto`, `IdContratante1`, `IdProyecto`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_contrato_estado` CHECK ((`Estado` in (_utf8mb4'A',_utf8mb4'I'))),
  CONSTRAINT `chk_contrato_fechas` CHECK (((`FechaInicio` is null) or (`FechaFin` is null) or (`FechaFin` >= `FechaInicio`))),
  CONSTRAINT `chk_contrato_importe` CHECK (((`ImporteTotal` is null) or (`ImporteTotal` >= 0))),
  CONSTRAINT `chk_contrato_moneda` CHECK ((`Moneda` in (_utf8mb4'PEN',_utf8mb4'USD'))),
  CONSTRAINT `chk_contrato_padre_segun_tipo` CHECK ((((`TipoContrato` = _utf8mb4'PRINCIPAL') and (`IdContratoPadre` is null)) or ((`TipoContrato` in (_utf8mb4'ADENDA',_utf8mb4'MODIFICATORIA')) and (`IdContratoPadre` is not null)))),
  CONSTRAINT `chk_contrato_tipo` CHECK ((`TipoContrato` in (_utf8mb4'PRINCIPAL',_utf8mb4'ADENDA',_utf8mb4'MODIFICATORIA')))
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_contratos_bi_validar_jerarquia` BEFORE INSERT ON `contratosdeproyectos` FOR EACH ROW BEGIN
    DECLARE vTipoPadre VARCHAR(20) DEFAULT NULL;

    SET NEW.TipoContrato = UPPER(TRIM(NEW.TipoContrato));
    SET NEW.Moneda = UPPER(TRIM(NEW.Moneda));
    SET NEW.Estado = UPPER(TRIM(NEW.Estado));

    IF NEW.IdContratoProyecto IS NOT NULL
       AND NEW.IdContratoProyecto <> 0
       AND NEW.IdContratoPadre = NEW.IdContratoProyecto THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Un contrato no puede ser padre de si mismo';
    END IF;

    IF NEW.TipoContrato = 'PRINCIPAL' THEN

        IF NEW.IdContratoPadre IS NOT NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Un contrato PRINCIPAL no puede tener contrato padre';
        END IF;

    ELSEIF NEW.TipoContrato IN ('ADENDA','MODIFICATORIA') THEN

        IF NEW.IdContratoPadre IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Una ADENDA/MODIFICATORIA debe tener contrato padre';
        END IF;

        SELECT MAX(TipoContrato)
          INTO vTipoPadre
          FROM contratosdeproyectos
         WHERE IdContratoProyecto = NEW.IdContratoPadre
           AND IdContratante1 = NEW.IdContratante1
           AND IdProyecto = NEW.IdProyecto;

        IF vTipoPadre IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'El contrato padre no existe o pertenece a otra empresa/proyecto';
        END IF;

        IF vTipoPadre <> 'PRINCIPAL' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Una ADENDA/MODIFICATORIA solo puede depender de un contrato PRINCIPAL';
        END IF;

    ELSE
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'TipoContrato invalido';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_contratos_bu_validar_jerarquia` BEFORE UPDATE ON `contratosdeproyectos` FOR EACH ROW BEGIN
    DECLARE vTipoPadre VARCHAR(20) DEFAULT NULL;
    DECLARE vHijos INT DEFAULT 0;

    SET NEW.TipoContrato = UPPER(TRIM(NEW.TipoContrato));
    SET NEW.Moneda = UPPER(TRIM(NEW.Moneda));
    SET NEW.Estado = UPPER(TRIM(NEW.Estado));

    IF NEW.IdContratoPadre IS NOT NULL
       AND NEW.IdContratoPadre = NEW.IdContratoProyecto THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Un contrato no puede ser padre de si mismo';
    END IF;

    SELECT COUNT(*)
      INTO vHijos
      FROM contratosdeproyectos
     WHERE IdContratoPadre = OLD.IdContratoProyecto;

    IF vHijos > 0 THEN

        IF NEW.TipoContrato <> 'PRINCIPAL' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Un contrato con adendas/modificatorias debe permanecer como PRINCIPAL';
        END IF;

        IF NEW.IdContratante1 <> OLD.IdContratante1
           OR NEW.IdProyecto <> OLD.IdProyecto THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'No se puede cambiar empresa/proyecto de un contrato que tiene hijos';
        END IF;
    END IF;

    IF NEW.TipoContrato = 'PRINCIPAL' THEN

        IF NEW.IdContratoPadre IS NOT NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Un contrato PRINCIPAL no puede tener contrato padre';
        END IF;

    ELSEIF NEW.TipoContrato IN ('ADENDA','MODIFICATORIA') THEN

        IF NEW.IdContratoPadre IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Una ADENDA/MODIFICATORIA debe tener contrato padre';
        END IF;

        SELECT MAX(TipoContrato)
          INTO vTipoPadre
          FROM contratosdeproyectos
         WHERE IdContratoProyecto = NEW.IdContratoPadre
           AND IdContratante1 = NEW.IdContratante1
           AND IdProyecto = NEW.IdProyecto;

        IF vTipoPadre IS NULL THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'El contrato padre no existe o pertenece a otra empresa/proyecto';
        END IF;

        IF vTipoPadre <> 'PRINCIPAL' THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Una ADENDA/MODIFICATORIA solo puede depender de un contrato PRINCIPAL';
        END IF;

    ELSE
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'TipoContrato invalido';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `control_mac`
--

DROP TABLE IF EXISTS `control_mac`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `control_mac` (
  `id_control` int NOT NULL AUTO_INCREMENT,
  `id_usuario` int NOT NULL,
  `mac_address` varchar(20) NOT NULL,
  `nombre_pc` varchar(100) DEFAULT NULL,
  `ultima_sesion` datetime DEFAULT NULL,
  `inicio_instalacion` datetime DEFAULT NULL,
  `dia_finalizacion` datetime DEFAULT NULL,
  `estado` varchar(20) DEFAULT 'PENDIENTE',
  PRIMARY KEY (`id_control`),
  KEY `fk_usuario_mac` (`id_usuario`),
  CONSTRAINT `fk_usuario_mac` FOREIGN KEY (`id_usuario`) REFERENCES `usuarios` (`IdUsuario`) ON DELETE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=32 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `coordinadores`
--

DROP TABLE IF EXISTS `coordinadores`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `coordinadores` (
  `id_coordinador` int NOT NULL AUTO_INCREMENT,
  `nombre_coordinador` varchar(150) NOT NULL,
  `celular_coordinador` varchar(15) DEFAULT NULL,
  PRIMARY KEY (`id_coordinador`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `credenciales`
--

DROP TABLE IF EXISTS `credenciales`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `credenciales` (
  `IdCredencial` int NOT NULL AUTO_INCREMENT,
  `Correo` varchar(200) DEFAULT NULL,
  `Clave` varchar(200) DEFAULT NULL,
  `Alias` varchar(100) DEFAULT NULL,
  `Descripcion` varchar(200) DEFAULT NULL,
  `fechacreacion` datetime DEFAULT NULL,
  `fechaactualizacion` datetime DEFAULT NULL,
  PRIMARY KEY (`IdCredencial`)
) ENGINE=InnoDB AUTO_INCREMENT=51 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `cuenta_plataforma`
--

DROP TABLE IF EXISTS `cuenta_plataforma`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `cuenta_plataforma` (
  `id_cuenta` int NOT NULL AUTO_INCREMENT,
  `id_plataforma` int NOT NULL,
  `usuario` varchar(260) DEFAULT NULL,
  `contrasena` varchar(255) NOT NULL,
  PRIMARY KEY (`id_cuenta`),
  KEY `fk_cuenta_plataforma` (`id_plataforma`),
  CONSTRAINT `fk_cuenta_plataforma` FOREIGN KEY (`id_plataforma`) REFERENCES `plataforma` (`id_plataforma`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=345 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `cuentasbancarias`
--

DROP TABLE IF EXISTS `cuentasbancarias`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `cuentasbancarias` (
  `IdCuentaBancaria` int NOT NULL AUTO_INCREMENT,
  `IdBanco` int DEFAULT NULL,
  `TipoPropietario` char(7) DEFAULT NULL,
  `Nombres` varchar(50) DEFAULT NULL,
  `NroCuenta` varchar(50) DEFAULT NULL,
  `NroCuentaInterbancaria` varchar(50) DEFAULT NULL,
  `TipoMoneda` char(1) DEFAULT NULL,
  `FechaCreacion` date DEFAULT NULL,
  PRIMARY KEY (`IdCuentaBancaria`),
  KEY `IdBanco` (`IdBanco`),
  CONSTRAINT `cuentasbancarias_ibfk_1` FOREIGN KEY (`IdBanco`) REFERENCES `bancos` (`IdBanco`)
) ENGINE=InnoDB AUTO_INCREMENT=81 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `departamentos`
--

DROP TABLE IF EXISTS `departamentos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `departamentos` (
  `IdDepartamento` int NOT NULL AUTO_INCREMENT,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdDepartamento`)
) ENGINE=InnoDB AUTO_INCREMENT=30 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `depositosbanco`
--

DROP TABLE IF EXISTS `depositosbanco`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `depositosbanco` (
  `IdDepositoBancario` int NOT NULL AUTO_INCREMENT,
  `IdBanco` int DEFAULT NULL,
  `FechaAbono` date DEFAULT NULL,
  `MontoTotalDepositado` decimal(18,2) NOT NULL,
  `Moneda` char(3) NOT NULL DEFAULT 'PEN' COMMENT 'Codigo ISO de moneda del deposito, por ejemplo PEN o USD',
  `TipoCambio` decimal(12,6) DEFAULT NULL COMMENT 'Tipo de cambio informativo del deposito cuando corresponda',
  `NumeroOperacion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdDepositoBancario`),
  KEY `IdBanco` (`IdBanco`),
  KEY `idx_depositosbanco_banco_fecha` (`IdBanco`,`FechaAbono`),
  CONSTRAINT `fk_depositosbanco_banco` FOREIGN KEY (`IdBanco`) REFERENCES `bancos` (`IdBanco`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_depositosbanco_moneda` CHECK ((`Moneda` in (_utf8mb4'PEN',_utf8mb4'USD'))),
  CONSTRAINT `chk_depositosbanco_monto` CHECK ((`MontoTotalDepositado` > 0)),
  CONSTRAINT `chk_depositosbanco_tipocambio` CHECK (((`TipoCambio` is null) or (`TipoCambio` > 0)))
) ENGINE=InnoDB AUTO_INCREMENT=341 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_depositosbanco_bu_validar` BEFORE UPDATE ON `depositosbanco` FOR EACH ROW BEGIN
    DECLARE vTotalConsumido DECIMAL(18,2);
    DECLARE vCantidadAplicaciones INT;

    SELECT
        COALESCE(SUM(pf.MontoConsumidoDeposito), 0),
        COUNT(*)
      INTO vTotalConsumido, vCantidadAplicaciones
      FROM pagosfactura pf
     WHERE pf.IdDepositoBancario = OLD.IdDepositoBancario;

    IF NEW.MontoTotalDepositado + 0.01 < vTotalConsumido THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'No puede reducir el deposito por debajo del total ya aplicado';
    END IF;

    IF vCantidadAplicaciones > 0
       AND NEW.Moneda <> OLD.Moneda THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'No puede cambiar la moneda de un deposito que ya tiene aplicaciones';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `detalles_asistencia`
--

DROP TABLE IF EXISTS `detalles_asistencia`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `detalles_asistencia` (
  `IdDetalleAsistencia` int NOT NULL AUTO_INCREMENT,
  `IdAsistencia` int DEFAULT NULL,
  `IdEmpleado` int DEFAULT NULL,
  `Fecha` date DEFAULT NULL,
  `Hora_Entrada` time DEFAULT NULL,
  `Hora_Salida` time DEFAULT NULL,
  `Duracion` time DEFAULT NULL,
  `Observaciones` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`IdDetalleAsistencia`),
  KEY `IdAsistencia` (`IdAsistencia`),
  KEY `IdEmpleado` (`IdEmpleado`),
  CONSTRAINT `detalles_asistencia_ibfk_1` FOREIGN KEY (`IdAsistencia`) REFERENCES `asistencias` (`IdAsistencia`),
  CONSTRAINT `detalles_asistencia_ibfk_2` FOREIGN KEY (`IdEmpleado`) REFERENCES `empleados` (`IdEmpleado`)
) ENGINE=InnoDB AUTO_INCREMENT=382 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `detracciones`
--

DROP TABLE IF EXISTS `detracciones`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `detracciones` (
  `IdDetraccion` int NOT NULL AUTO_INCREMENT,
  `IdComprobante` int NOT NULL,
  `NumeroConstancia` varchar(100) DEFAULT NULL,
  `MontoDetraccion` decimal(18,2) DEFAULT NULL,
  `FechaDetraccion` date DEFAULT NULL,
  `PorcentajeDetraccion` decimal(5,2) DEFAULT NULL COMMENT 'Tasa historica aplicable; por ejemplo 10.00 o 12.00. NULL si no aplica/no se conoce',
  `HipervinculoDetraccion` varchar(1000) DEFAULT NULL,
  `Estado` varchar(20) NOT NULL DEFAULT 'PENDIENTE' COMMENT 'REGISTRADA, NO_UBICADA, NO_APLICA, PENDIENTE',
  `Observacion` varchar(500) DEFAULT NULL,
  PRIMARY KEY (`IdDetraccion`),
  UNIQUE KEY `uq_detracciones_comprobante` (`IdComprobante`),
  KEY `IdComprobante` (`IdComprobante`),
  CONSTRAINT `fk_detracciones_comprobante` FOREIGN KEY (`IdComprobante`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_detraccion_estado` CHECK ((`Estado` in (_utf8mb4'REGISTRADA',_utf8mb4'NO_UBICADA',_utf8mb4'NO_APLICA',_utf8mb4'PENDIENTE'))),
  CONSTRAINT `chk_detraccion_monto` CHECK (((`MontoDetraccion` is null) or (`MontoDetraccion` > 0))),
  CONSTRAINT `chk_detraccion_no_aplica` CHECK (((`Estado` <> _utf8mb4'NO_APLICA') or ((`NumeroConstancia` is null) and (`MontoDetraccion` is null) and (`FechaDetraccion` is null) and (`PorcentajeDetraccion` is null) and (`HipervinculoDetraccion` is null)))),
  CONSTRAINT `chk_detraccion_no_ubicada` CHECK (((`Estado` <> _utf8mb4'NO_UBICADA') or ((`NumeroConstancia` is null) and (`FechaDetraccion` is null) and (`HipervinculoDetraccion` is null)))),
  CONSTRAINT `chk_detraccion_porcentaje` CHECK (((`PorcentajeDetraccion` is null) or ((`PorcentajeDetraccion` > 0) and (`PorcentajeDetraccion` <= 100)))),
  CONSTRAINT `chk_detraccion_registrada` CHECK (((`Estado` <> _utf8mb4'REGISTRADA') or ((`NumeroConstancia` is not null) and (trim(`NumeroConstancia`) <> _utf8mb4'') and (`MontoDetraccion` is not null) and (`FechaDetraccion` is not null) and (`PorcentajeDetraccion` is not null))))
) ENGINE=InnoDB AUTO_INCREMENT=558 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_detracciones_bi_solo_factura` BEFORE INSERT ON `detracciones` FOR EACH ROW BEGIN
    DECLARE vCodigoSunat VARCHAR(10);

    SELECT tc.CodigoSunat
      INTO vCodigoSunat
      FROM comprobantespago cp
      JOIN tiposcomprobante tc
        ON tc.IdTipoComprobante = cp.IdTipoComprobante
     WHERE cp.IdComprobante = NEW.IdComprobante;

    IF vCodigoSunat IS NULL OR vCodigoSunat <> '01' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La detraccion solo puede asociarse a un comprobante tipo 01 FACTURA';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_detracciones_bu_solo_factura` BEFORE UPDATE ON `detracciones` FOR EACH ROW BEGIN
    DECLARE vCodigoSunat VARCHAR(10);

    SELECT tc.CodigoSunat
      INTO vCodigoSunat
      FROM comprobantespago cp
      JOIN tiposcomprobante tc
        ON tc.IdTipoComprobante = cp.IdTipoComprobante
     WHERE cp.IdComprobante = NEW.IdComprobante;

    IF vCodigoSunat IS NULL OR vCodigoSunat <> '01' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La detraccion solo puede asociarse a un comprobante tipo 01 FACTURA';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `documentos_pdf`
--

DROP TABLE IF EXISTS `documentos_pdf`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `documentos_pdf` (
  `id` int NOT NULL AUTO_INCREMENT,
  `nombre_archivo` varchar(255) DEFAULT NULL,
  `extension` varchar(10) DEFAULT NULL,
  `contenido_bytes` longblob,
  `fecha_guardado` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `empleados`
--

DROP TABLE IF EXISTS `empleados`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `empleados` (
  `IdEmpleado` int NOT NULL,
  `IdCarrera` int DEFAULT NULL,
  `IdInstitucionEducativa` int DEFAULT NULL,
  `IdArea` int DEFAULT NULL,
  `IdFacultad` int DEFAULT NULL,
  `IdTipoEmpleado` int DEFAULT NULL,
  `IdCargo` int DEFAULT NULL,
  `Apellidos` varchar(100) DEFAULT NULL,
  `Nombres` varchar(100) DEFAULT NULL,
  `FechaNacimiento` date DEFAULT NULL,
  `Correo` varchar(100) DEFAULT NULL,
  `Dni` char(8) DEFAULT NULL,
  `Celular` char(9) DEFAULT NULL,
  `Distrito` varchar(50) DEFAULT NULL,
  `Direccion` varchar(100) DEFAULT NULL,
  `CodigoEstudiante` varchar(20) DEFAULT NULL,
  `Ciclo` varchar(20) DEFAULT NULL,
  `estado` char(1) DEFAULT NULL,
  `anio` varchar(4) DEFAULT NULL,
  `mes` varchar(2) DEFAULT NULL,
  PRIMARY KEY (`IdEmpleado`),
  KEY `IdCarrera` (`IdCarrera`),
  KEY `IdInstitucionEducativa` (`IdInstitucionEducativa`),
  KEY `IdArea` (`IdArea`),
  KEY `IdFacultad` (`IdFacultad`),
  KEY `IdTipoEmpleado` (`IdTipoEmpleado`),
  KEY `IdCargo` (`IdCargo`),
  CONSTRAINT `empleados_ibfk_1` FOREIGN KEY (`IdCarrera`) REFERENCES `carreras` (`IdCarrera`),
  CONSTRAINT `empleados_ibfk_2` FOREIGN KEY (`IdInstitucionEducativa`) REFERENCES `institucioneseducativas` (`IdInstitucionEducativa`),
  CONSTRAINT `empleados_ibfk_3` FOREIGN KEY (`IdArea`) REFERENCES `areas` (`IdArea`),
  CONSTRAINT `empleados_ibfk_4` FOREIGN KEY (`IdFacultad`) REFERENCES `facultades` (`IdFacultad`),
  CONSTRAINT `empleados_ibfk_5` FOREIGN KEY (`IdTipoEmpleado`) REFERENCES `tiposempleados` (`IdTipoEmpleado`),
  CONSTRAINT `empleados_ibfk_6` FOREIGN KEY (`IdCargo`) REFERENCES `cargos` (`IdCargo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `empleados_temporal`
--

DROP TABLE IF EXISTS `empleados_temporal`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `empleados_temporal` (
  `Id_Temporal` int NOT NULL AUTO_INCREMENT,
  `Nombres` varchar(100) DEFAULT NULL,
  `Apellidos` varchar(100) DEFAULT NULL,
  `DNI` char(8) DEFAULT NULL,
  `FechaNacimiento` varchar(50) DEFAULT NULL,
  `Celular` varchar(15) DEFAULT NULL,
  `Correo` varchar(100) DEFAULT NULL,
  `Direccion` varchar(255) DEFAULT NULL,
  `Distrito` varchar(100) DEFAULT NULL,
  `Carrera_Texto` varchar(100) DEFAULT NULL,
  `IdArea` int DEFAULT '1',
  `IdCargo` int DEFAULT '1',
  `IdTipoEmpleado` int DEFAULT '1',
  PRIMARY KEY (`Id_Temporal`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `empresaemisora`
--

DROP TABLE IF EXISTS `empresaemisora`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `empresaemisora` (
  `IdEmpresaEmisora` int NOT NULL AUTO_INCREMENT,
  `RUC` varchar(11) NOT NULL,
  `RazonSocial` varchar(200) NOT NULL,
  `NombreComercial` varchar(200) DEFAULT NULL,
  `DireccionFiscal` varchar(300) NOT NULL,
  `Ubigeo` varchar(6) DEFAULT NULL,
  `VigenciaDesde` date DEFAULT NULL,
  `VigenciaHasta` date DEFAULT NULL,
  `EsActual` tinyint(1) NOT NULL DEFAULT '0',
  PRIMARY KEY (`IdEmpresaEmisora`),
  KEY `idx_empresaemisora_ruc` (`RUC`),
  CONSTRAINT `chk_empresaemisora_actual` CHECK ((`EsActual` in (0,1))),
  CONSTRAINT `chk_empresaemisora_ruc` CHECK ((char_length(`RUC`) = 11)),
  CONSTRAINT `chk_empresaemisora_vigencia` CHECK (((`VigenciaHasta` is null) or (`VigenciaDesde` is null) or (`VigenciaHasta` >= `VigenciaDesde`)))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `estadoentidades`
--

DROP TABLE IF EXISTS `estadoentidades`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `estadoentidades` (
  `codigo` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(200) NOT NULL,
  `tipo` char(2) NOT NULL,
  PRIMARY KEY (`codigo`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `experiencialaboral`
--

DROP TABLE IF EXISTS `experiencialaboral`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `experiencialaboral` (
  `IdExperienciaLaboral` int NOT NULL AUTO_INCREMENT,
  `Empresa` varchar(100) DEFAULT NULL,
  `FechaInicio` date DEFAULT NULL,
  `FechaFin` date DEFAULT NULL,
  `CargoAnterior` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdExperienciaLaboral`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `facultades`
--

DROP TABLE IF EXISTS `facultades`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `facultades` (
  `IdFacultad` int NOT NULL AUTO_INCREMENT,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdFacultad`)
) ENGINE=InnoDB AUTO_INCREMENT=34 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `horario`
--

DROP TABLE IF EXISTS `horario`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `horario` (
  `idhorario` int NOT NULL AUTO_INCREMENT,
  `nombre_apellidos` varchar(200) DEFAULT NULL,
  `idcarrera` int DEFAULT NULL,
  `dni` char(8) DEFAULT NULL,
  `celular` char(9) DEFAULT NULL,
  `lunes_he` varchar(5) DEFAULT NULL,
  `lunes_hs` varchar(5) DEFAULT NULL,
  `martes_he` varchar(5) DEFAULT NULL,
  `martes_hs` varchar(5) DEFAULT NULL,
  `miercoles_he` varchar(5) DEFAULT NULL,
  `miercoles_hs` varchar(5) DEFAULT NULL,
  `jueves_he` varchar(5) DEFAULT NULL,
  `jueves_hs` varchar(5) DEFAULT NULL,
  `viernes_he` varchar(5) DEFAULT NULL,
  `viernes_hs` varchar(5) DEFAULT NULL,
  `sabado_he` varchar(5) DEFAULT NULL,
  `sabado_hs` varchar(5) DEFAULT NULL,
  `domingo_he` varchar(5) DEFAULT NULL,
  `domingo_hs` varchar(5) DEFAULT NULL,
  PRIMARY KEY (`idhorario`),
  KEY `fk_horario_carrera` (`idcarrera`),
  CONSTRAINT `fk_horario_carrera` FOREIGN KEY (`idcarrera`) REFERENCES `carreras` (`IdCarrera`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=103 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `institucioneseducativas`
--

DROP TABLE IF EXISTS `institucioneseducativas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `institucioneseducativas` (
  `IdInstitucionEducativa` int NOT NULL AUTO_INCREMENT,
  `Ruc` char(20) DEFAULT NULL,
  `RazonSocial` varchar(100) DEFAULT NULL,
  `Direccion` varchar(255) DEFAULT NULL,
  `Sede` varchar(100) DEFAULT NULL,
  `IdUbigeo` varchar(6) DEFAULT NULL,
  PRIMARY KEY (`IdInstitucionEducativa`),
  UNIQUE KEY `UC_Ruc` (`Ruc`)
) ENGINE=InnoDB AUTO_INCREMENT=168 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Temporary view structure for view `listar_vista_comunicaciones`
--

DROP TABLE IF EXISTS `listar_vista_comunicaciones`;
/*!50001 DROP VIEW IF EXISTS `listar_vista_comunicaciones`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `listar_vista_comunicaciones` AS SELECT 
 1 AS `Id`,
 1 AS `IdPeriodo`,
 1 AS `NombreProyecto`,
 1 AS `Tipo`,
 1 AS `TipoDesc`,
 1 AS `CodDoc`,
 1 AS `Origen`,
 1 AS `Destino`,
 1 AS `Flujo`,
 1 AS `FlujoDesc`,
 1 AS `Asunto`,
 1 AS `Fecha`,
 1 AS `CodDocRespuesta`,
 1 AS `Estado`,
 1 AS `EstadoDesc`,
 1 AS `Enlace`,
 1 AS `Dias`*/;
SET character_set_client = @saved_cs_client;

--
-- Table structure for table `marcaciones`
--

DROP TABLE IF EXISTS `marcaciones`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `marcaciones` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dni` varchar(8) NOT NULL,
  `fecha` varchar(10) NOT NULL,
  `horas` varchar(5) NOT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=17305 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `marcas`
--

DROP TABLE IF EXISTS `marcas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `marcas` (
  `IdMarca` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(200) DEFAULT NULL,
  PRIMARY KEY (`IdMarca`)
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `modulos`
--

DROP TABLE IF EXISTS `modulos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `modulos` (
  `IdModulo` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdModulo`)
) ENGINE=InnoDB AUTO_INCREMENT=11 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `monedas`
--

DROP TABLE IF EXISTS `monedas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `monedas` (
  `CodigoMoneda` char(3) NOT NULL,
  `Nombre` varchar(60) NOT NULL,
  `Simbolo` varchar(10) DEFAULT NULL,
  `Activo` tinyint(1) NOT NULL DEFAULT '1',
  PRIMARY KEY (`CodigoMoneda`),
  CONSTRAINT `chk_moneda_activo` CHECK ((`Activo` in (0,1)))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `notascredito`
--

DROP TABLE IF EXISTS `notascredito`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `notascredito` (
  `IdComprobanteNC` int NOT NULL,
  `IdComprobanteReferencia` int NOT NULL,
  `TipoAfectacion` varchar(20) NOT NULL COMMENT 'ANULACION, DESCUENTO, AJUSTE, MODIFICACION, CORRECCION, OTRO',
  `AfectaSaldo` tinyint(1) NOT NULL DEFAULT '1',
  `Motivo` varchar(1000) DEFAULT NULL,
  PRIMARY KEY (`IdComprobanteNC`),
  KEY `idx_notacredito_referencia` (`IdComprobanteReferencia`),
  CONSTRAINT `fk_notacredito_comprobante_nc` FOREIGN KEY (`IdComprobanteNC`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_notacredito_comprobante_referencia` FOREIGN KEY (`IdComprobanteReferencia`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_notacredito_afectasaldo` CHECK ((`AfectaSaldo` in (0,1))),
  CONSTRAINT `chk_notacredito_no_autorreferencia` CHECK ((`IdComprobanteNC` <> `IdComprobanteReferencia`)),
  CONSTRAINT `chk_notacredito_tipoafectacion` CHECK ((`TipoAfectacion` in (_utf8mb4'ANULACION',_utf8mb4'DESCUENTO',_utf8mb4'AJUSTE',_utf8mb4'MODIFICACION',_utf8mb4'CORRECCION',_utf8mb4'OTRO')))
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `objetosestudio`
--

DROP TABLE IF EXISTS `objetosestudio`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `objetosestudio` (
  `IdObjetoEstudio` int NOT NULL AUTO_INCREMENT,
  `descripcion` varchar(200) NOT NULL,
  PRIMARY KEY (`IdObjetoEstudio`),
  UNIQUE KEY `uq_objetosestudio_descripcion` (`descripcion`)
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `pagoscuotas`
--

DROP TABLE IF EXISTS `pagoscuotas`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `pagoscuotas` (
  `IdPago` int NOT NULL AUTO_INCREMENT,
  `IdComprobante` int NOT NULL,
  `IdBanco` int DEFAULT NULL,
  `FechaAbono` date DEFAULT NULL,
  `MontoAbonado` decimal(18,2) DEFAULT NULL,
  `TipoCambioAbono` decimal(10,3) DEFAULT NULL,
  PRIMARY KEY (`IdPago`),
  KEY `IdComprobante` (`IdComprobante`),
  KEY `IdBanco` (`IdBanco`),
  CONSTRAINT `pagoscuotas_ibfk_1` FOREIGN KEY (`IdComprobante`) REFERENCES `comprobantespago` (`IdComprobante`),
  CONSTRAINT `pagoscuotas_ibfk_2` FOREIGN KEY (`IdBanco`) REFERENCES `bancos` (`IdBanco`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci COMMENT='LEGACY: no usar como fuente oficial de EECC. Modelo nuevo: depositosbanco + pagosfactura';
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `pagosfactura`
--

DROP TABLE IF EXISTS `pagosfactura`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `pagosfactura` (
  `IdPagoFactura` int NOT NULL AUTO_INCREMENT,
  `IdDepositoBancario` int NOT NULL,
  `IdComprobante` int NOT NULL,
  `MontoAplicado` decimal(18,2) NOT NULL COMMENT 'Importe aplicado en la moneda del comprobante',
  `MontoConsumidoDeposito` decimal(18,2) DEFAULT NULL COMMENT 'Importe consumido en la moneda del deposito',
  `TipoCambioAplicado` decimal(12,6) DEFAULT NULL COMMENT 'Requerido solo cuando deposito y comprobante tienen monedas distintas',
  PRIMARY KEY (`IdPagoFactura`),
  UNIQUE KEY `uq_pagosfactura_deposito_comprobante` (`IdDepositoBancario`,`IdComprobante`),
  KEY `IdDepositoBancario` (`IdDepositoBancario`),
  KEY `IdComprobante` (`IdComprobante`),
  CONSTRAINT `fk_pagosfactura_comprobante` FOREIGN KEY (`IdComprobante`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `fk_pagosfactura_deposito` FOREIGN KEY (`IdDepositoBancario`) REFERENCES `depositosbanco` (`IdDepositoBancario`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_pagosfactura_consumodeposito` CHECK (((`MontoConsumidoDeposito` is null) or (`MontoConsumidoDeposito` > 0))),
  CONSTRAINT `chk_pagosfactura_montoaplicado` CHECK ((`MontoAplicado` > 0)),
  CONSTRAINT `chk_pagosfactura_tipocambio` CHECK (((`TipoCambioAplicado` is null) or (`TipoCambioAplicado` > 0)))
) ENGINE=InnoDB AUTO_INCREMENT=424 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_pagosfactura_bi_validar` BEFORE INSERT ON `pagosfactura` FOR EACH ROW BEGIN
    DECLARE vMontoDeposito DECIMAL(18,2);
    DECLARE vMonedaDeposito CHAR(3);
    DECLARE vMonedaComprobante CHAR(3);
    DECLARE vCodigoSunat VARCHAR(10);
    DECLARE vTotalConsumido DECIMAL(18,2);

    SELECT d.MontoTotalDepositado, d.Moneda
      INTO vMontoDeposito, vMonedaDeposito
      FROM depositosbanco d
     WHERE d.IdDepositoBancario = NEW.IdDepositoBancario;

    IF vMontoDeposito IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'El deposito bancario indicado no existe';
    END IF;

    SELECT cp.Moneda, tc.CodigoSunat
      INTO vMonedaComprobante, vCodigoSunat
      FROM comprobantespago cp
      JOIN tiposcomprobante tc
        ON tc.IdTipoComprobante = cp.IdTipoComprobante
     WHERE cp.IdComprobante = NEW.IdComprobante;

    IF vCodigoSunat IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'El comprobante indicado no existe';
    END IF;

    IF vCodigoSunat <> '01' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Solo una FACTURA codigo SUNAT 01 puede recibir aplicaciones de pago';
    END IF;

    IF vMonedaDeposito = vMonedaComprobante THEN
        SET NEW.MontoConsumidoDeposito = NEW.MontoAplicado;
        SET NEW.TipoCambioAplicado = NULL;
    ELSE
        IF NEW.MontoConsumidoDeposito IS NULL
           OR NEW.MontoConsumidoDeposito <= 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Para monedas distintas debe indicar MontoConsumidoDeposito';
        END IF;

        IF NEW.TipoCambioAplicado IS NULL
           OR NEW.TipoCambioAplicado <= 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Para monedas distintas debe indicar TipoCambioAplicado';
        END IF;
    END IF;

    SELECT COALESCE(SUM(pf.MontoConsumidoDeposito), 0)
      INTO vTotalConsumido
      FROM pagosfactura pf
     WHERE pf.IdDepositoBancario = NEW.IdDepositoBancario;

    IF vTotalConsumido + NEW.MontoConsumidoDeposito > vMontoDeposito + 0.01 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La suma aplicada supera el monto total disponible del deposito';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
/*!50003 CREATE*/ /*!50017 DEFINER=`root`@`%`*/ /*!50003 TRIGGER `trg_pagosfactura_bu_validar` BEFORE UPDATE ON `pagosfactura` FOR EACH ROW BEGIN
    DECLARE vMontoDeposito DECIMAL(18,2);
    DECLARE vMonedaDeposito CHAR(3);
    DECLARE vMonedaComprobante CHAR(3);
    DECLARE vCodigoSunat VARCHAR(10);
    DECLARE vTotalConsumido DECIMAL(18,2);

    SELECT d.MontoTotalDepositado, d.Moneda
      INTO vMontoDeposito, vMonedaDeposito
      FROM depositosbanco d
     WHERE d.IdDepositoBancario = NEW.IdDepositoBancario;

    IF vMontoDeposito IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'El deposito bancario indicado no existe';
    END IF;

    SELECT cp.Moneda, tc.CodigoSunat
      INTO vMonedaComprobante, vCodigoSunat
      FROM comprobantespago cp
      JOIN tiposcomprobante tc
        ON tc.IdTipoComprobante = cp.IdTipoComprobante
     WHERE cp.IdComprobante = NEW.IdComprobante;

    IF vCodigoSunat IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'El comprobante indicado no existe';
    END IF;

    IF vCodigoSunat <> '01' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Solo una FACTURA codigo SUNAT 01 puede recibir aplicaciones de pago';
    END IF;

    IF vMonedaDeposito = vMonedaComprobante THEN
        SET NEW.MontoConsumidoDeposito = NEW.MontoAplicado;
        SET NEW.TipoCambioAplicado = NULL;
    ELSE
        IF NEW.MontoConsumidoDeposito IS NULL
           OR NEW.MontoConsumidoDeposito <= 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Para monedas distintas debe indicar MontoConsumidoDeposito';
        END IF;

        IF NEW.TipoCambioAplicado IS NULL
           OR NEW.TipoCambioAplicado <= 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Para monedas distintas debe indicar TipoCambioAplicado';
        END IF;
    END IF;

    SELECT COALESCE(SUM(pf.MontoConsumidoDeposito), 0)
      INTO vTotalConsumido
      FROM pagosfactura pf
     WHERE pf.IdDepositoBancario = NEW.IdDepositoBancario
       AND pf.IdPagoFactura <> OLD.IdPagoFactura;

    IF vTotalConsumido + NEW.MontoConsumidoDeposito > vMontoDeposito + 0.01 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'La suma aplicada supera el monto total disponible del deposito';
    END IF;
END */;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Table structure for table `periodos`
--

DROP TABLE IF EXISTS `periodos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `periodos` (
  `IdPeriodo` int NOT NULL AUTO_INCREMENT,
  `Mes` int DEFAULT NULL,
  `Anio` int DEFAULT NULL,
  `descripcion` varchar(100) DEFAULT NULL,
  `Alias` varchar(6) DEFAULT NULL,
  PRIMARY KEY (`IdPeriodo`)
) ENGINE=InnoDB AUTO_INCREMENT=26 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `personal`
--

DROP TABLE IF EXISTS `personal`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `personal` (
  `id_personal` int NOT NULL AUTO_INCREMENT,
  `id_proyecto_fk` int NOT NULL,
  `Nombre` varchar(100) DEFAULT NULL,
  `Apellidos` varchar(100) DEFAULT NULL,
  `Celular` varchar(15) NOT NULL,
  `Correo` varchar(150) NOT NULL,
  `DNI` varchar(12) NOT NULL,
  `Nombre_Coordinador` varchar(150) NOT NULL,
  `Celular_Coordinador` varchar(15) NOT NULL,
  PRIMARY KEY (`id_personal`),
  KEY `fk_p` (`id_proyecto_fk`),
  CONSTRAINT `fk_p` FOREIGN KEY (`id_proyecto_fk`) REFERENCES `proyectos_c` (`id_proyecto`)
) ENGINE=InnoDB AUTO_INCREMENT=67 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `plataforma`
--

DROP TABLE IF EXISTS `plataforma`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `plataforma` (
  `id_plataforma` int NOT NULL AUTO_INCREMENT,
  `id_universidad` int NOT NULL,
  `tipo_plataforma` varchar(100) DEFAULT NULL,
  `url` varchar(1000) DEFAULT NULL,
  PRIMARY KEY (`id_plataforma`),
  KEY `fk_plataforma_universidad` (`id_universidad`),
  CONSTRAINT `fk_plataforma_universidad` FOREIGN KEY (`id_universidad`) REFERENCES `universidad` (`id_universidad`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=345 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `precio_terreno`
--

DROP TABLE IF EXISTS `precio_terreno`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `precio_terreno` (
  `ID` int NOT NULL AUTO_INCREMENT,
  `DEPARTAMENTO` varchar(100) DEFAULT NULL,
  `PROVINCIA` varchar(100) DEFAULT NULL,
  `DISTRITO` varchar(100) DEFAULT NULL,
  `GRUPO_DE_TIERRA` varchar(50) DEFAULT NULL,
  `DESCRIPCION_DEL_GRUPO` text,
  `ALTITUD` varchar(100) DEFAULT NULL,
  `CALIDAD_AGROLOGICA` varchar(100) DEFAULT NULL,
  `VALOR_POR_HECTAREA` decimal(15,2) DEFAULT NULL,
  `VALOS_POR_M2` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`ID`)
) ENGINE=InnoDB AUTO_INCREMENT=57628 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `precio_terreno_backup`
--

DROP TABLE IF EXISTS `precio_terreno_backup`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `precio_terreno_backup` (
  `ID` int NOT NULL DEFAULT '0',
  `DEPARTAMENTO` varchar(100) DEFAULT NULL,
  `PROVINCIA` varchar(100) DEFAULT NULL,
  `DISTRITO` varchar(100) DEFAULT NULL,
  `GRUPO_DE_TIERRA` varchar(50) DEFAULT NULL,
  `DESCRIPCION_DEL_GRUPO` text,
  `ALTITUD` varchar(100) DEFAULT NULL,
  `CALIDAD_AGROLOGICA` varchar(100) DEFAULT NULL,
  `VALOR_POR_HECTAREA` varchar(50) DEFAULT NULL,
  `VALOS_POR_M2` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`ID`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `proveedores`
--

DROP TABLE IF EXISTS `proveedores`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `proveedores` (
  `IdProveedor` int NOT NULL AUTO_INCREMENT,
  `Nombres` varchar(100) DEFAULT NULL,
  `Direccion` varchar(255) DEFAULT NULL,
  `Correo` varchar(100) DEFAULT NULL,
  `Telefono` char(20) DEFAULT NULL,
  `celular` varchar(20) DEFAULT NULL,
  `Ruc` char(11) DEFAULT NULL,
  `idrubro` varchar(100) DEFAULT NULL,
  `estado` varchar(50) DEFAULT NULL,
  `idUbigeo` varchar(6) DEFAULT NULL,
  PRIMARY KEY (`IdProveedor`),
  UNIQUE KEY `UC_Ruc_Prov` (`Ruc`)
) ENGINE=InnoDB AUTO_INCREMENT=483 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `proyectos`
--

DROP TABLE IF EXISTS `proyectos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `proyectos` (
  `IdProyecto` int NOT NULL AUTO_INCREMENT,
  `Nombre` varchar(5000) NOT NULL,
  `Servicio` varchar(5000) DEFAULT NULL,
  PRIMARY KEY (`IdProyecto`)
) ENGINE=InnoDB AUTO_INCREMENT=132 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `proyectos_c`
--

DROP TABLE IF EXISTS `proyectos_c`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `proyectos_c` (
  `id_proyecto` int NOT NULL AUTO_INCREMENT,
  `nombre_proyecto` varchar(255) NOT NULL,
  `id_coordinador_fk` int DEFAULT NULL /*!80023 INVISIBLE */,
  PRIMARY KEY (`id_proyecto`),
  UNIQUE KEY `nombre_proyecto` (`nombre_proyecto`),
  KEY `fk_proy_coord` (`id_coordinador_fk`),
  CONSTRAINT `fk_proy_coord` FOREIGN KEY (`id_coordinador_fk`) REFERENCES `coordinadores` (`id_coordinador`)
) ENGINE=InnoDB AUTO_INCREMENT=19 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `proyectoxcontratante`
--

DROP TABLE IF EXISTS `proyectoxcontratante`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `proyectoxcontratante` (
  `IdProyectoxContratante` int NOT NULL AUTO_INCREMENT,
  `IdProyecto` int NOT NULL,
  `IdContratante` int NOT NULL,
  PRIMARY KEY (`IdProyectoxContratante`),
  UNIQUE KEY `uq_proyectoxcontratante_contratante_proyecto` (`IdContratante`,`IdProyecto`),
  KEY `IdProyecto` (`IdProyecto`),
  KEY `IdContratante` (`IdContratante`),
  CONSTRAINT `proyectoxcontratante_ibfk_1` FOREIGN KEY (`IdProyecto`) REFERENCES `proyectos` (`IdProyecto`),
  CONSTRAINT `proyectoxcontratante_ibfk_2` FOREIGN KEY (`IdContratante`) REFERENCES `contratantes` (`IdContratante`)
) ENGINE=InnoDB AUTO_INCREMENT=196 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `proyectoxobjetoestudio`
--

DROP TABLE IF EXISTS `proyectoxobjetoestudio`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `proyectoxobjetoestudio` (
  `IdProyectoxObjectoEstudio` int NOT NULL AUTO_INCREMENT,
  `IdProyecto` int NOT NULL,
  `IdObjetoEstudio` int NOT NULL,
  `Estado` varchar(1) DEFAULT NULL,
  PRIMARY KEY (`IdProyectoxObjectoEstudio`),
  UNIQUE KEY `uq_proyectoxobjetoestudio_proyecto_objeto` (`IdProyecto`,`IdObjetoEstudio`),
  KEY `IdProyecto` (`IdProyecto`),
  KEY `proyectoxobjetoestudio_ibfk_2` (`IdObjetoEstudio`),
  CONSTRAINT `proyectoxobjetoestudio_ibfk_1` FOREIGN KEY (`IdProyecto`) REFERENCES `proyectos` (`IdProyecto`),
  CONSTRAINT `proyectoxobjetoestudio_ibfk_2` FOREIGN KEY (`IdObjetoEstudio`) REFERENCES `objetosestudio` (`IdObjetoEstudio`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `reciboshonorarios`
--

DROP TABLE IF EXISTS `reciboshonorarios`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `reciboshonorarios` (
  `IdReciboHonorario` int NOT NULL AUTO_INCREMENT,
  `NroRecibo` varchar(20) DEFAULT NULL,
  `Ruc` char(11) DEFAULT NULL,
  `Nombres` varchar(100) DEFAULT NULL,
  `Apellidos` varchar(100) DEFAULT NULL,
  `Distrito` varchar(50) DEFAULT NULL,
  `Direccion` varchar(100) DEFAULT NULL,
  `FormaPago` varchar(50) DEFAULT NULL,
  `Concepto` varchar(500) DEFAULT NULL,
  `ImporteNeto` decimal(18,2) DEFAULT NULL,
  `RetencionIr` decimal(18,2) DEFAULT NULL,
  `ImporteTotal` decimal(18,2) DEFAULT NULL,
  `FechaEmision` date DEFAULT NULL,
  PRIMARY KEY (`IdReciboHonorario`)
) ENGINE=InnoDB AUTO_INCREMENT=15 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `red_social`
--

DROP TABLE IF EXISTS `red_social`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `red_social` (
  `id_red` int NOT NULL AUTO_INCREMENT,
  `id_universidad` int NOT NULL,
  `tipo_redsocial` varchar(100) DEFAULT NULL,
  `url` text,
  PRIMARY KEY (`id_red`),
  KEY `fk_redsocial_universidad` (`id_universidad`),
  CONSTRAINT `fk_redsocial_universidad` FOREIGN KEY (`id_universidad`) REFERENCES `universidad` (`id_universidad`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=345 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `regularizacionesfactura`
--

DROP TABLE IF EXISTS `regularizacionesfactura`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `regularizacionesfactura` (
  `IdRegularizacion` bigint NOT NULL AUTO_INCREMENT,
  `IdComprobante` int NOT NULL,
  `TipoRegularizacion` varchar(30) NOT NULL COMMENT 'LIQUIDACION, COMPENSACION, AJUSTE, OTRO',
  `MontoRegularizado` decimal(18,2) NOT NULL,
  `FechaRegularizacion` date DEFAULT NULL,
  `HipervinculoDocumento` varchar(1000) DEFAULT NULL,
  `Observacion` varchar(1000) DEFAULT NULL,
  `Estado` varchar(20) NOT NULL DEFAULT 'REGISTRADA' COMMENT 'REGISTRADA, ANULADA',
  PRIMARY KEY (`IdRegularizacion`),
  KEY `idx_regularizacion_comprobante` (`IdComprobante`),
  CONSTRAINT `fk_regularizacion_comprobante` FOREIGN KEY (`IdComprobante`) REFERENCES `comprobantespago` (`IdComprobante`) ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT `chk_regularizacion_estado` CHECK ((`Estado` in (_utf8mb4'REGISTRADA',_utf8mb4'ANULADA'))),
  CONSTRAINT `chk_regularizacion_monto` CHECK ((`MontoRegularizado` > 0)),
  CONSTRAINT `chk_regularizacion_tipo` CHECK ((`TipoRegularizacion` in (_utf8mb4'LIQUIDACION',_utf8mb4'COMPENSACION',_utf8mb4'AJUSTE',_utf8mb4'OTRO')))
) ENGINE=InnoDB AUTO_INCREMENT=2 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `reporte_semanal`
--

DROP TABLE IF EXISTS `reporte_semanal`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `reporte_semanal` (
  `id` int NOT NULL AUTO_INCREMENT,
  `fecha` varchar(20) NOT NULL,
  `apellidos_nombres` varchar(150) DEFAULT NULL,
  `celular` varchar(20) DEFAULT NULL,
  `cargo` varchar(50) DEFAULT 'Practicante',
  `area` varchar(100) DEFAULT NULL,
  `hora_entrada_1` varchar(20) DEFAULT NULL,
  `hora_salida_1` varchar(20) DEFAULT NULL,
  `break_tiempo` varchar(20) DEFAULT NULL,
  `hora_entrada_2` varchar(20) DEFAULT NULL,
  `hora_salida_2` varchar(20) DEFAULT NULL,
  `total_horas_laboradas` varchar(20) DEFAULT NULL,
  `total_horas_con_break` varchar(20) DEFAULT NULL,
  `actividad` text,
  `coordinador` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `fecha` (`fecha`,`apellidos_nombres`)
) ENGINE=InnoDB AUTO_INCREMENT=1119 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `reportes_mensuales`
--

DROP TABLE IF EXISTS `reportes_mensuales`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `reportes_mensuales` (
  `id` int NOT NULL AUTO_INCREMENT,
  `fecha` varchar(20) DEFAULT NULL,
  `nombre` varchar(150) DEFAULT NULL,
  `tipo` varchar(50) DEFAULT NULL,
  `horario` varchar(100) DEFAULT NULL,
  `actividad` text,
  `hora_envio` varchar(20) DEFAULT NULL,
  `area` varchar(100) DEFAULT NULL,
  `celular` varchar(20) DEFAULT NULL,
  `id_mensaje` varchar(150) DEFAULT NULL,
  `fecha_procesado` timestamp NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=392 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `representante`
--

DROP TABLE IF EXISTS `representante`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `representante` (
  `id_representante` int NOT NULL AUTO_INCREMENT,
  `id_universidad` int NOT NULL,
  `nombre_representante` varchar(200) NOT NULL,
  `cargo` varchar(150) DEFAULT NULL,
  `ruc` varchar(20) DEFAULT NULL,
  PRIMARY KEY (`id_representante`),
  KEY `fk_representante_universidad` (`id_universidad`),
  CONSTRAINT `fk_representante_universidad` FOREIGN KEY (`id_universidad`) REFERENCES `universidad` (`id_universidad`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=173 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `segformulario`
--

DROP TABLE IF EXISTS `segformulario`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `segformulario` (
  `idformulario` varchar(4) NOT NULL,
  `nombre` varchar(100) DEFAULT NULL,
  `descripcion` varchar(100) DEFAULT NULL,
  `codmodulo` char(2) NOT NULL,
  PRIMARY KEY (`idformulario`,`codmodulo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `segmenu`
--

DROP TABLE IF EXISTS `segmenu`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `segmenu` (
  `codigo` varchar(20) NOT NULL,
  `etiqueta` varchar(100) NOT NULL,
  `nivel1` char(2) NOT NULL,
  `nivel2` char(2) NOT NULL,
  `nivel3` char(2) NOT NULL,
  `codigoFormulario` varchar(50) DEFAULT NULL,
  `nombreIcono` varchar(30) DEFAULT NULL,
  `codmodulo` varchar(2) NOT NULL,
  PRIMARY KEY (`codigo`,`codmodulo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `segmenuxperfil`
--

DROP TABLE IF EXISTS `segmenuxperfil`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `segmenuxperfil` (
  `codperfil` char(2) NOT NULL,
  `codmenu` varchar(4) NOT NULL,
  `codmodulo` varchar(2) NOT NULL,
  PRIMARY KEY (`codperfil`,`codmenu`,`codmodulo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `segperfil`
--

DROP TABLE IF EXISTS `segperfil`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `segperfil` (
  `codperfil` varchar(2) NOT NULL,
  `nomperfil` varchar(100) DEFAULT NULL,
  `codmodulo` varchar(2) NOT NULL,
  PRIMARY KEY (`codperfil`,`codmodulo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `segusuarioxperfil`
--

DROP TABLE IF EXISTS `segusuarioxperfil`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `segusuarioxperfil` (
  `codperfil` varchar(2) NOT NULL,
  `nombreusuario` varchar(100) NOT NULL,
  PRIMARY KEY (`codperfil`,`nombreusuario`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `tiposcomprobante`
--

DROP TABLE IF EXISTS `tiposcomprobante`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tiposcomprobante` (
  `IdTipoComprobante` int NOT NULL AUTO_INCREMENT,
  `CodigoSunat` varchar(2) NOT NULL,
  `Descripcion` varchar(100) NOT NULL,
  PRIMARY KEY (`IdTipoComprobante`),
  UNIQUE KEY `uq_tiposcomprobante_codigosunat` (`CodigoSunat`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `tiposdocumentos`
--

DROP TABLE IF EXISTS `tiposdocumentos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tiposdocumentos` (
  `IdTipoDocumento` int NOT NULL AUTO_INCREMENT,
  `IdModulo` int DEFAULT NULL,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdTipoDocumento`),
  KEY `IdModulo` (`IdModulo`),
  CONSTRAINT `tiposdocumentos_ibfk_1` FOREIGN KEY (`IdModulo`) REFERENCES `modulos` (`IdModulo`)
) ENGINE=InnoDB AUTO_INCREMENT=8 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `tiposempleados`
--

DROP TABLE IF EXISTS `tiposempleados`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tiposempleados` (
  `IdTipoEmpleado` int NOT NULL AUTO_INCREMENT,
  `Descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`IdTipoEmpleado`)
) ENGINE=InnoDB AUTO_INCREMENT=13 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `tpm_temporal`
--

DROP TABLE IF EXISTS `tpm_temporal`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `tpm_temporal` (
  `id` int NOT NULL AUTO_INCREMENT,
  `dni` varchar(20) DEFAULT NULL,
  `nombres` varchar(100) DEFAULT NULL,
  `apellidos` varchar(100) DEFAULT NULL,
  `codigo_estudiante` varchar(50) DEFAULT NULL,
  `fecha_nacimiento` varchar(50) DEFAULT NULL,
  `direccion` varchar(255) DEFAULT NULL,
  `celular` varchar(20) DEFAULT NULL,
  `carrera` varchar(100) DEFAULT NULL,
  `universidad` varchar(100) DEFAULT NULL,
  `ciclo` varchar(20) DEFAULT NULL,
  `correo` varchar(150) DEFAULT NULL,
  `fechaingreso` varchar(50) DEFAULT NULL,
  `fechasalida` varchar(50) DEFAULT NULL,
  `estadovigencia` varchar(20) DEFAULT NULL,
  `iduniversidad` varchar(50) DEFAULT NULL,
  `idcarrera` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=88 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `transferenciasbancarias`
--

DROP TABLE IF EXISTS `transferenciasbancarias`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `transferenciasbancarias` (
  `IdTransferenciaBancaria` int NOT NULL AUTO_INCREMENT,
  `IdPeriodo` int DEFAULT NULL,
  `NroOperacion` varchar(20) DEFAULT NULL,
  `CuentaOrigen` varchar(30) DEFAULT NULL,
  `CuentaDestino` varchar(30) DEFAULT NULL,
  `Fecha` date DEFAULT NULL,
  PRIMARY KEY (`IdTransferenciaBancaria`),
  KEY `IdPeriodo` (`IdPeriodo`),
  CONSTRAINT `transferenciasbancarias_ibfk_1` FOREIGN KEY (`IdPeriodo`) REFERENCES `periodos` (`IdPeriodo`)
) ENGINE=InnoDB AUTO_INCREMENT=3 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ubicacion`
--

DROP TABLE IF EXISTS `ubicacion`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ubicacion` (
  `id_ubicacion` int NOT NULL AUTO_INCREMENT,
  `direccion` varchar(255) NOT NULL,
  `departamento` varchar(100) DEFAULT NULL,
  `provincia` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`id_ubicacion`)
) ENGINE=InnoDB AUTO_INCREMENT=173 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `ubigeo`
--

DROP TABLE IF EXISTS `ubigeo`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `ubigeo` (
  `idubigeo` varchar(6) NOT NULL,
  `nomdep` varchar(250) DEFAULT NULL,
  `nomprov` varchar(250) DEFAULT NULL,
  `nomdist` varchar(250) DEFAULT NULL,
  `nomcapital` varchar(250) DEFAULT NULL,
  `codregnat` varchar(45) DEFAULT NULL,
  `regnatural` varchar(250) DEFAULT NULL,
  PRIMARY KEY (`idubigeo`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `unidadmedida`
--

DROP TABLE IF EXISTS `unidadmedida`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `unidadmedida` (
  `idunidadmedida` int NOT NULL,
  `descripcion` varchar(100) DEFAULT NULL,
  PRIMARY KEY (`idunidadmedida`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `universidad`
--

DROP TABLE IF EXISTS `universidad`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `universidad` (
  `id_universidad` int NOT NULL AUTO_INCREMENT,
  `nombre_universidad` varchar(200) NOT NULL,
  `tipo_universidad` varchar(100) DEFAULT NULL,
  `id_ubicacion` int DEFAULT NULL,
  PRIMARY KEY (`id_universidad`),
  KEY `fk_universidad_ubicacion` (`id_ubicacion`),
  CONSTRAINT `fk_universidad_ubicacion` FOREIGN KEY (`id_ubicacion`) REFERENCES `ubicacion` (`id_ubicacion`) ON DELETE SET NULL ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=173 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Table structure for table `usuarios`
--

DROP TABLE IF EXISTS `usuarios`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `usuarios` (
  `IdUsuario` int NOT NULL AUTO_INCREMENT,
  `username` varchar(100) DEFAULT NULL,
  `pass` varchar(100) DEFAULT NULL,
  `estado` char(1) DEFAULT NULL,
  `codigoempresa` int DEFAULT NULL,
  PRIMARY KEY (`IdUsuario`),
  UNIQUE KEY `username_UNIQUE` (`username`)
) ENGINE=InnoDB AUTO_INCREMENT=21 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Temporary view structure for view `verPersonalSinDatos`
--

DROP TABLE IF EXISTS `verPersonalSinDatos`;
/*!50001 DROP VIEW IF EXISTS `verPersonalSinDatos`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `verPersonalSinDatos` AS SELECT 
 1 AS `celular`,
 1 AS `dni`,
 1 AS `correo`,
 1 AS `apellidos`,
 1 AS `nombres`,
 1 AS `idarea`,
 1 AS `idcargo`,
 1 AS `IdEmpleado`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `verproductosxalmacen`
--

DROP TABLE IF EXISTS `verproductosxalmacen`;
/*!50001 DROP VIEW IF EXISTS `verproductosxalmacen`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `verproductosxalmacen` AS SELECT 
 1 AS `IdArticulo`,
 1 AS `nombrearticulo`,
 1 AS `anio`,
 1 AS `mes`,
 1 AS `cantidad`,
 1 AS `idalmacen`,
 1 AS `nombrealmacen`,
 1 AS `movimiento`*/;
SET character_set_client = @saved_cs_client;

--
-- Table structure for table `viaticos`
--

DROP TABLE IF EXISTS `viaticos`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `viaticos` (
  `IdViatico` int NOT NULL AUTO_INCREMENT,
  `IdEmpleado` int DEFAULT NULL,
  `IdPeriodo` int DEFAULT NULL,
  `Descripcion` varchar(100) DEFAULT NULL,
  `Pasaje` decimal(18,2) DEFAULT NULL,
  `Menu` decimal(18,2) DEFAULT NULL,
  PRIMARY KEY (`IdViatico`),
  KEY `IdEmpleado` (`IdEmpleado`),
  KEY `IdPeriodo` (`IdPeriodo`),
  CONSTRAINT `viaticos_ibfk_1` FOREIGN KEY (`IdEmpleado`) REFERENCES `empleados` (`IdEmpleado`),
  CONSTRAINT `viaticos_ibfk_2` FOREIGN KEY (`IdPeriodo`) REFERENCES `periodos` (`IdPeriodo`)
) ENGINE=InnoDB AUTO_INCREMENT=41 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Temporary view structure for view `vista_comprobante_excel`
--

DROP TABLE IF EXISTS `vista_comprobante_excel`;
/*!50001 DROP VIEW IF EXISTS `vista_comprobante_excel`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vista_comprobante_excel` AS SELECT 
 1 AS `TipoComprobante`,
 1 AS `Comprobante`,
 1 AS `FechaEmision`,
 1 AS `RUC`,
 1 AS `Contratante`,
 1 AS `Direccion`,
 1 AS `Proyecto`,
 1 AS `Descripcion`,
 1 AS `ValorVenta`,
 1 AS `IGV`,
 1 AS `Total`,
 1 AS `Moneda`,
 1 AS `MontoDetraccion`,
 1 AS `DepositoAEfectuar`,
 1 AS `DepositoBanco`,
 1 AS `FechaAbono`,
 1 AS `Banco`,
 1 AS `Saldo`,
 1 AS `Estado`*/;
SET character_set_client = @saved_cs_client;

--
-- Temporary view structure for view `vistaestadofacturacion`
--

DROP TABLE IF EXISTS `vistaestadofacturacion`;
/*!50001 DROP VIEW IF EXISTS `vistaestadofacturacion`*/;
SET @saved_cs_client     = @@character_set_client;
/*!50503 SET character_set_client = utf8mb4 */;
/*!50001 CREATE VIEW `vistaestadofacturacion` AS SELECT 
 1 AS `Tipo`,
 1 AS `Serie`,
 1 AS `Correlativo`,
 1 AS `FechaEmision`,
 1 AS `RUC`,
 1 AS `Contratante`,
 1 AS `Proyecto`,
 1 AS `ValorVenta`,
 1 AS `IGV`,
 1 AS `Total`,
 1 AS `MontoDetraccion`,
 1 AS `DepositoAEfectuar`,
 1 AS `DepositoBanco`,
 1 AS `FechaAbono`,
 1 AS `Banco`,
 1 AS `Saldo`,
 1 AS `Estado`,
 1 AS `Observacion`*/;
SET character_set_client = @saved_cs_client;

--
-- Dumping routines for database 'gmingenieros'
--
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_areas"(
    IN p_idarea INT,
    IN p_descripcion VARCHAR(100)
)
BEGIN
    UPDATE areas 
    SET descripcion = p_descripcion 
    WHERE IdArea = p_idarea;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_articulos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_articulos"(
    IN p_Id INT,
    IN p_IdCategoria INT,
    IN p_IdMarca INT,
    IN p_Caracteristicas VARCHAR(400),
    IN p_Descripcion VARCHAR(400),
    IN p_Cantidad DECIMAL(10,2)
)
BEGIN
    UPDATE articulos SET 
        IdCategoria = p_IdCategoria,
        IdMarca = p_IdMarca,
        caracteristicas = p_Caracteristicas,
        descripcion = p_Descripcion,
        cantidad = p_Cantidad
    WHERE IdArticulo = p_Id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_asistencia`(
xId INT,
xHora CHAR(8)
)
BEGIN
	UPDATE asistencias SET Hora = xHora WHERE Id = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_cabeceracomprobante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_cabeceracomprobante`(in xNumeroComprobante varchar(20), in xFechaEmision varchar (10), 
in xFechaVencimiento varchar (10), 
in xSubTotal decimal (18,2), 
in xIgv decimal(18,2),in xTotal decimal(18,2), 
in xIdProveedores int,in xIdTipoDocumento int)
BEGIN
update cabeceracomprobante set 
FechaEmision=STR_TO_DATE(xFechaEmision, '%d/%m/%Y'),
FechaVencimiento=STR_TO_DATE(xFechaVencimiento, '%d/%m/%Y'),
SubTotal=xSubTotal, 
Igv=xIgv,
Total=xTotal, 
IdProveedores=xIdProveedores, 
IdTipoDocumento=xIdTipoDocumento
where NumeroComprobante=xNumeroComprobante;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_cajachica` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_cajachica`(
    IN p_IdCajaChica VARCHAR(10),
    IN p_IdTransferenciaBancaria VARCHAR(10),
    IN p_Fecha DATE,
    IN p_Descripcion VARCHAR(100),
    IN p_Entrada FLOAT,
    IN p_Salida FLOAT,
    IN p_Saldo FLOAT
)
BEGIN
    UPDATE cajachica
    SET
        IdTransferenciaBancaria = p_IdTransferenciaBancaria,
        Fecha = p_Fecha,
        Descripcion = p_Descripcion,
        Entrada = p_Entrada,
        Salida = p_Salida,
        Saldo = p_Saldo
    WHERE IdCajaChica = p_IdCajaChica;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_cargos"(
    IN p_id INT,
    IN p_descripcion VARCHAR(100)
)
BEGIN
    UPDATE cargos 
    SET Descripcion = p_descripcion 
    WHERE IdCargo = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_carreras` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_carreras"(
    IN xId VARCHAR(20),
    IN xDescripcion VARCHAR(100)
)
BEGIN
    UPDATE carreras 
    SET Descripcion = xDescripcion
    WHERE IdCarrera = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_categorias"(
    IN p_id INT,
    IN p_descripcion VARCHAR(100)
)
BEGIN
    UPDATE categorias
    SET Descripcion = p_descripcion
    WHERE IdCategoria = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_comunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_comunicacion`(
    IN parIdComunicacion INT,
    IN parIdPeriodo VARCHAR(10),
    IN parNomProy VARCHAR(100),
    IN parTipo VARCHAR(100),
    IN parCodDoc VARCHAR(20),
    IN parOrigen VARCHAR(100),
    IN parDestino VARCHAR(100),
    IN parFlujo VARCHAR(100),
    IN parAsunto VARCHAR(200),
    IN parFecha DATE,
    IN parCodDocRespuesta VARCHAR(20),
    IN parEstado VARCHAR(100),
    IN parEnlace VARCHAR(200)
)
BEGIN
    UPDATE comunicaciones
    SET 
        IdPeriodo = parIdPeriodo,
        NombreProyecto = parNomProy,
        Tipo = parTipo,
        CodDoc = parCodDoc,
        Origen = parOrigen,
        Destino = parDestino,
        Flujo = parFlujo,
        Asunto = parAsunto,
        Fecha = parFecha,
        CodDocRespuesta = parCodDocRespuesta,
        Estado = parEstado,
        Enlace = parEnlace
    WHERE IdComunicacion = parIdComunicacion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_contactos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_contactos`(
IN `xId` int, 
IN `xNombre` VARCHAR(100), 
IN `xFechaNacimiento` VARCHAR(10), 
IN `xPersonasRelacionadas` VARCHAR(100), 
IN `xEmpresa` VARCHAR(100),
IN `xCuentas` VARCHAR(100),
IN `xClave` VARCHAR(100), 
IN `xCargo` VARCHAR(100), 
IN `xCorreo` VARCHAR(100), 
IN `xTelefono` CHAR(9), 
IN `xDepartamento` VARCHAR(100), 
IN `xDireccion` VARCHAR(100), 
IN `xNotas` VARCHAR(200))
BEGIN
update contactos 
set 
Nombre=xNombre, 
FechaNacimiento=xFechaNacimiento, 
PersonasRelacionadas=xPersonasRelacionadas,
Empresa=xEmpresa,
Cuentas=xCuentas,
Clave=xClave, 
Cargo=xCargo, 
Correo=xCorreo, 
Telefono=xTelefono, 
Departamento=xDepartamento, 
Direccion=xDireccion, Notas=xNotas
where IdContacto=xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_contratoxproyectos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_contratoxproyectos`(in xIdContratoProyecto int, 
in xIdProyecto int,
in xNroDocumentoProyecto varchar(100), 
in xIdContratante1 int, 
in xFechaInicio date, 
in xFechaFin date, 
in xImporteTotal decimal(18,2), 
in xEstado char(1), 
in xObservacion varchar(200))
BEGIN
update contratosdeproyectos
set IdProyecto = xIdProyecto,
NroDocumentoProyecto= xNroDocumentoProyecto,
IdContratante1= xIdContratante1,

FechaInicio = xFechaInicio,
FechaFin = xFechaFin,
ImporteTotal = xImporteTotal,

Estado = xEstado,
Observacion=xObservacion
where  IdContratoProyecto = xIdContratoProyecto;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_contratoxproyectos_v2` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_contratoxproyectos_v2"(
    IN xIdContratoProyecto INT,
    IN xIdProyecto INT,
    IN xNroDocumentoProyecto VARCHAR(150),
    IN xIdContratante INT,
    IN xFechaInicio DATE,
    IN xFechaFin DATE,
    IN xImporteTotal DECIMAL(18,2),
    IN xMoneda CHAR(3),
    IN xEstado CHAR(1),
    IN xObservacion VARCHAR(500),
    IN xIdContratoPadre INT,
    IN xTipoContrato VARCHAR(20)
)
BEGIN
    UPDATE contratosdeproyectos
       SET IdProyecto = xIdProyecto,
           NroDocumentoProyecto = NULLIF(TRIM(xNroDocumentoProyecto), ''),
           IdContratante1 = xIdContratante,
           FechaInicio = xFechaInicio,
           FechaFin = xFechaFin,
           ImporteTotal = xImporteTotal,
           Moneda = UPPER(COALESCE(NULLIF(TRIM(xMoneda), ''), 'PEN')),
           Estado = UPPER(COALESCE(NULLIF(TRIM(xEstado), ''), 'A')),
           Observacion = NULLIF(TRIM(xObservacion), ''),
           IdContratoPadre = xIdContratoPadre,
           TipoContrato = UPPER(COALESCE(NULLIF(TRIM(xTipoContrato), ''), 'PRINCIPAL'))
     WHERE IdContratoProyecto = xIdContratoProyecto;

    SELECT ROW_COUNT() AS FilasActualizadas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_credencial` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_credencial"(
in xidcredencial varchar(10),
in xcorreo varchar(200),
in xclave varchar(200), 
in xalias varchar(100), 
in xdescripcion varchar(200)
)
BEGIN
	UPDATE credenciales 
    SET
    correo = xcorreo,
    clave = xclave, 
    alias = xalias, 
    descripcion = xdescripcion, 
    fechaactualizacion = CONVERT_TZ(NOW(), '+00:00', '-05:00')
    WHERE IdCredencial = xidcredencial;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_cuenta` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_cuenta`(
	IN xId INT,
    IN xTipoPropietario CHAR(7),
    IN xNombres VARCHAR(50),
    IN xBanco INT,
	IN xCCC VARCHAR(50),
    IN xCCI VARCHAR(50),
    IN xTipoMoneda CHAR(1)
)
BEGIN
	UPDATE cuentasbancarias
    SET  TipoPropietario = xTipoPropietario,
         IdBanco = xBanco,
         Nombres = xNombres,
         NroCuenta = xCCC,
         NroCuentaInterbancaria = xCCI,
         TipoMoneda = xTipoMoneda,
         FechaCreacion = CURDATE()  -- Establecer la fecha actual
    WHERE IdCuentaBancaria = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_datos_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_datos_empleado`(
IN xId int, 
IN xApellidos VARCHAR(100), 
IN xNombres VARCHAR(100), 
IN xFechaNacimiento VARCHAR(10), 
IN xCorreo VARCHAR(100), 
IN xDni CHAR(8), 
IN xCelular CHAR(9), 
IN xDistrito VARCHAR(50), 
IN xDireccion VARCHAR(100), 
IN xIdArea int, IN xIdCargo int, 
IN xIdTipoEmpleado int
)
BEGIN
UPDATE empleados SET Apellidos = xApellidos,
Nombres = xNombres,
FechaNacimiento = STR_TO_DATE(xFechaNacimiento, '%d/%m/%Y'),
Correo = xCorreo,
Dni = xDni,
Celular = xCelular,
Distrito = xDistrito,
Direccion = xDireccion,
IdArea = xIdArea,
IdCargo = xIdCargo,
IdTipoEmpleado = xIdTipoEmpleado
WHERE IdEmpleado = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_departamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_departamentos"(
IN xId VARCHAR(20),
IN xDescripcion VARCHAR(100)
)
BEGIN
UPDATE departamentos 
SET Descripcion = xDescripcion
WHERE IdDepartamento = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_detalle_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_detalle_asistencia`(
    IN xId_detalle INT,
    IN xHora CHAR(8)
)
BEGIN
    -- Declaramos las variables
    DECLARE v_hora_entrada TIME;
    DECLARE v_hora_salida TIME;
    DECLARE v_duracion TIME;

    -- Insertarmos los valores correspondientes
    -- en la variables creadas
    SELECT Hora_entrada, Hora_salida, v_duracion
    INTO v_hora_entrada, v_hora_salida, v_duracion
    FROM detalles_asistencia
    WHERE Id = xId_detalle;

    -- Convertir xHora a TIME
    SET xHora = STR_TO_DATE(xHora, '%H:%i:%s');

    IF v_hora_salida IS NULL THEN
        -- Actualizar la hora de salida
        IF xHora < v_hora_entrada THEN
            -- Cambiar posicion de hora de entrada y salida
            UPDATE detalles_asistencia
            SET Hora_entrada = xHora,
                Hora_salida = v_hora_entrada,
                Duracion = TIMEDIFF(v_hora_entrada, xHora)
            WHERE Id = xId_detalle;
        ELSE
            -- Actualizar hora de salida y calcular duracion
            UPDATE detalles_asistencia
            SET Hora_salida = xHora,
                Duracion = TIMEDIFF(xHora, v_hora_entrada)
            WHERE Id = xId_detalle;
        END IF;
    ELSE
        -- Actualizar hora de entrada y recalcular la duracion
        UPDATE detalles_asistencia
        SET Hora_entrada = xHora,
            Duracion = TIMEDIFF(v_hora_salida, xHora)
        WHERE Id = xId_detalle;
    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_empleados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_empleados`(
IN xId int,
IN xApellidos VARCHAR(100),
IN xNombres VARCHAR(100),
IN xFechaNacimiento DATE,
IN xCorreo VARCHAR(100),
IN xDni CHAR(8),
IN xCelular CHAR(9),
IN xDireccion VARCHAR(100),
IN xCodigoEstudiante VARCHAR(100),
IN xIdCarrera int,
IN xIdCiclo int,
IN xIdInstitucionEducativa int,
IN xIdArea int,
IN xIdFacultad int,
IN xIdTipoEmpleado int,
IN xIdCargo int
)
BEGIN
UPDATE empleados SET Apellidos= xApellidos, Nombres=xNombres, Correo=xCorreo, Dni=xDni, Celular=xCelular, Direccion=xDireccion, IdCarrera=xIdCarrera, IdCiclo=xIdCiclo, IdInstitucionEducativa=xIdInstitucionEducativa, IdArea=xIdArea, IdFxultad=xIdFxultad, 
IdTipoEmpleado=xIdTipoEmpleado, IdCargo=xIdCargo
WHERE Id=xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_facultades` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_facultades"(
IN xId VARCHAR(20),
IN xDescripcion VARCHAR(100)
)
BEGIN
UPDATE facultades SET Descripcion = xDescripcion
WHERE IdFacultad = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_horario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_horario"(
	IN xIdHorario INT,
	IN xDni CHAR(8),
    IN xNombre_Apellidos VARCHAR(200),
    IN xIdCarrera INT,
	IN xCelular CHAR(9),
	IN xLunes_he VARCHAR(5),
	IN xLunes_hs VARCHAR(5),
	IN xMartes_he VARCHAR(5),
	IN xMartes_hs VARCHAR(5),
	IN xMiercoles_he VARCHAR(5),
	IN xMiercoles_hs VARCHAR(5),
	IN xJueves_he VARCHAR(5),
	IN xJueves_hs VARCHAR(5),
	IN xViernes_he VARCHAR(5),
	IN xViernes_hs VARCHAR(5),
	IN xSabado_he VARCHAR(5),
	IN xSabado_hs VARCHAR(5),
	IN xDomingo_he VARCHAR(5),
	IN xDomingo_hs VARCHAR(5)
)
BEGIN
UPDATE horario SET
	dni = xDni,
    nombre_apellidos = xNombre_Apellidos,
	idcarrera = xIdCarrera,
	celular = xCelular,
	lunes_he = xLunes_he,
	lunes_hs = xLunes_hs,
	martes_he = xMartes_he,
	martes_hs = xMartes_hs,
	miercoles_he = xMiercoles_he,
	miercoles_hs = xMiercoles_hs,
	jueves_he = xJueves_he,
	jueves_hs = xJueves_hs,
	viernes_he = xViernes_he,
	viernes_hs = xViernes_hs,
	sabado_he = xSabado_he,
	sabado_hs = xSabado_hs,
	domingo_he = xDomingo_he,
	domingo_hs = xDomingo_hs
	WHERE idhorario = xIdHorario;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_instituciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_instituciones"(
    IN xId VARCHAR(20),
    IN xRuc CHAR(20),
    IN xRazonSocial VARCHAR(100),
    IN xDireccion VARCHAR(100),
    IN xSede VARCHAR(100)
)
BEGIN
    UPDATE institucioneseducativas
    SET Ruc = xRuc, RazonSocial = xRazonSocial, Direccion = xDireccion, Sede = xSede
    WHERE IdInstitucionEducativa = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_modulo`(IN `xId` int, IN `xDescripcion` VARCHAR(100))
BEGIN
UPDATE modulos SET Descripcion=xDescripcion
where IdModulo=xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_observacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_observacion`(
IN xId INT,
IN xObservacion VARCHAR(255)
)
BEGIN
	UPDATE detalle_asistencia
    SET Observaciones = xObservacion
    WHERE Id = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_perfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_perfil"(IN p_codperfil VARCHAR(2), IN p_nomperfil VARCHAR(100), IN p_codmodulo VARCHAR(2))
BEGIN
    UPDATE segperfil
    SET nomperfil = p_nomperfil, codmodulo = p_codmodulo
    WHERE codperfil = p_codperfil;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_periodos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_periodos"(
    IN xId varchar(10),
    IN xDescripcion VARCHAR(100)
)
BEGIN
    DECLARE numMes INT;

    -- Convertir el nombre del mes a número
    SET numMes = CASE LOWER(xDescripcion)
        WHEN 'enero' THEN 1
        WHEN 'febrero' THEN 2
        WHEN 'marzo' THEN 3
        WHEN 'abril' THEN 4
        WHEN 'mayo' THEN 5
        WHEN 'junio' THEN 6
        WHEN 'julio' THEN 7
        WHEN 'agosto' THEN 8
        WHEN 'septiembre' THEN 9
        WHEN 'octubre' THEN 10
        WHEN 'noviembre' THEN 11
        WHEN 'diciembre' THEN 12
        ELSE 0
    END;

    -- Actualizar todos los campos relacionados
    UPDATE periodos
    SET
        Descripcion = xDescripcion,
        Mes = numMes,
        Anio = 2025,
        Alias = CONCAT(LPAD(numMes, 2, '0'), '2025')
    WHERE IdPeriodo = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_proveedores` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_proveedores"(
    IN xIdProveedor INT,
    IN xIdUbigeo VARCHAR(6),  
    IN xNombres VARCHAR(100), 
    IN xDireccion VARCHAR(255), 
    IN xCorreo VARCHAR(100), 
    IN xTelefono CHAR(20), 
    IN xCelular VARCHAR(20),
    IN xRuc CHAR(11),
    IN xidrubro CHAR(4),
    IN xEstado VARCHAR(50)
)
BEGIN
    UPDATE proveedores
    SET
        idUbigeo = xIdUbigeo,
        Nombres  = xNombres,
        Direccion= xDireccion,
        Correo   = xCorreo,
        Telefono = xTelefono,
        Celular  = xCelular,
        Ruc      = xRuc,
        idrubro    = xidrubro,
        Estado   = xEstado
    WHERE IdProveedor = xIdProveedor;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_proyectoxobjetoestudio` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_proyectoxobjetoestudio`(in xidproyecto int, 
in xidobjetoestudio int, in xestado varchar(1))
BEGIN
	update proyectoxobjetoestudio  
    set estado = xestado
    where idproyecto = xidproyecto
    and idobjetoestudio = xidobjetoestudio;
	
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_recibo_honorario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_recibo_honorario"(
    IN xId INT,
    IN xNroRecibo VARCHAR(20),
    IN xRuc CHAR(11),
    IN xNombres VARCHAR(100),
    IN xApellidos VARCHAR(100),
    IN xDistrito VARCHAR(50),
    IN xDireccion VARCHAR(100),
    IN xFormaPago VARCHAR(50),
    IN xConcepto VARCHAR(100),
    IN xImporteNeto DECIMAL(18,2),
    IN xRetencionIr DECIMAL(18,2),
    IN xImporteTotal DECIMAL(18,2),
    IN xFechaEmision DATE
)
BEGIN
    UPDATE reciboshonorarios
    SET 
        NroRecibo = xNroRecibo,
        Ruc = xRuc, 
        Nombres = xNombres,
        Apellidos = xApellidos,
        Distrito = xDistrito,
        Direccion = xDireccion,
        FormaPago = xFormaPago,
        Concepto = xConcepto,
        ImporteNeto = xImporteNeto,
        RetencionIr = xRetencionIr,
        ImporteTotal = xImporteTotal,
        FechaEmision = xFechaEmision 
    WHERE IdReciboHonorario = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_reporte_semanal` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_reporte_semanal"(
    IN xId INT,
    IN xFecha DATE,
    IN xTipo VARCHAR(20),     -- 'Entrada' o 'Salida' (Columna C del Excel)
    IN xHorario VARCHAR(50),  -- El rango de horas (Columna D del Excel)
    IN xActividad TEXT,       -- Descripción (Columna E del Excel)
    IN xHoraEnvio TIME,       -- Hora de envío (Columna F del Excel)
    IN xArea VARCHAR(100)     -- Área técnica (Columna G del Excel)
)
BEGIN
    -- 1. Asegurar que el trabajador esté en la tabla de reportes
    INSERT IGNORE INTO reporte_semanal (ITEM) VALUES (xId);

    -- 2. Direccionar según el día de la semana y el Tipo (Entrada/Salida)
    CASE DAYOFWEEK(xFecha)
        WHEN 5 THEN -- JUEVES (.J)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .J`=xFecha, `ENTRADA .J`=xHoraEnvio, `ACTIVIDAD .J`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .J`=xHoraEnvio, `ACTIVIDAD .J`=xActividad WHERE ITEM=xId;
            END IF;
            
        WHEN 6 THEN -- VIERNES (.V)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .V`=xFecha, `ENTRADA .V`=xHoraEnvio, `ACTIVIDAD .V`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .V`=xHoraEnvio, `ACTIVIDAD .V`=xActividad WHERE ITEM=xId;
            END IF;

        WHEN 7 THEN -- SÁBADO (.S)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .S`=xFecha, `ENTRADA .S`=xHoraEnvio, `ACTIVIDAD .S`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .S`=xHoraEnvio, `ACTIVIDAD .S`=xActividad WHERE ITEM=xId;
            END IF;

        WHEN 2 THEN -- LUNES (.L)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .L`=xFecha, `ENTRADA .L`=xHoraEnvio, `ACTIVIDAD .L`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .L`=xHoraEnvio, `ACTIVIDAD .L`=xActividad WHERE ITEM=xId;
            END IF;

        WHEN 3 THEN -- MARTES (.M)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .M`=xFecha, `ENTRADA .M`=xHoraEnvio, `ACTIVIDAD .M`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .M`=xHoraEnvio, `ACTIVIDAD .M`=xActividad WHERE ITEM=xId;
            END IF;

        WHEN 4 THEN -- MIÉRCOLES (.Mi)
            IF xTipo = 'Entrada' THEN 
                UPDATE reporte_semanal SET `FECHA .Mi`=xFecha, `ENTRADA .Mi`=xHoraEnvio, `ACTIVIDAD .Mi`=xActividad WHERE ITEM=xId;
            ELSE 
                UPDATE reporte_semanal SET `SALIDA .Mi`=xHoraEnvio, `ACTIVIDAD .Mi`=xActividad WHERE ITEM=xId;
            END IF;
    END CASE;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_tipodocumento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_tipodocumento`(IN `xId` int, IN `xDescripcion` VARCHAR(100), IN `xIdModulo` int)
BEGIN
UPDATE tiposdocumentos SET  Descripcion = xDescripcion,
 IdModulo = xIdModulo
WHERE IdTipoDocumento = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_tipoempleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_tipoempleado"(
    IN p_id INT,
    IN p_descripcion VARCHAR(100)
)
BEGIN
    UPDATE tiposempleados 
    SET Descripcion = p_descripcion 
    WHERE IdTipoEmpleado = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_transferencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_transferencia"(
    IN pIdTransferenciaBancaria INT,
    IN pIdPeriodo INT,
    IN pNroOperacion VARCHAR(20),
    IN pCuentaOrigen INT,
    IN pCuentaDestino INT,
    IN pFecha DATE
)
BEGIN
    UPDATE transferenciasbancarias
    SET
        IdPeriodo = pIdPeriodo,
        NroOperacion = pNroOperacion,
        CuentaOrigen = pCuentaOrigen,
        CuentaDestino = pCuentaDestino,
        Fecha = pFecha
    WHERE IdTransferenciaBancaria = pIdTransferenciaBancaria;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_usuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "actualizar_usuario"(
    IN p_IdUsuario INT, 
    IN p_username VARCHAR(100), 
    IN p_pass VARCHAR(100), 
    IN p_estado CHAR(1), 
    IN p_codperfil VARCHAR(2)
)
BEGIN
    -- Actualizamos los datos del usuario en la tabla 'usuarios'
    UPDATE usuarios
    SET username = p_username, pass = p_pass, estado = p_estado, codigoempresa = 1
    WHERE IdUsuario = p_IdUsuario;  -- Usamos la clave primaria para actualizar

    -- Actualizamos el perfil del usuario en la tabla 'segusuarioxperfil'
    UPDATE segusuarioxperfil
    SET codperfil = p_codperfil
    WHERE nombreusuario = p_username;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `actualizar_viaticos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `actualizar_viaticos`(
IN xId INT,
IN xDescripcion VARCHAR(100),
IN xPasaje DECIMAL(18, 2),
IN xMenu DECIMAL(18, 2),
IN xIdEmpleado int,
IN xIdPeriodo int
)
BEGIN
	UPDATE viaticos 
    SET Descripcion = xDescripcion,
    Pasaje = xPasaje,
    Menu = xMenu,
    IdEmpleado = xIdEmpleado,
    IdPeriodo = xIdPeriodo
    WHERE IdViatico = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `buscar_comunicaciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `buscar_comunicaciones`(
    IN p_origen VARCHAR(100),
    IN p_destino VARCHAR(100),
    IN p_flujo VARCHAR(50),
    IN p_estado VARCHAR(50),
    IN p_fecha_inicio DATE,
    IN p_fecha_fin DATE
)
BEGIN
    SELECT 
        IdComunicacion, 
        IdPeriodo, 
        NombreProyecto, 
        Tipo, 
        CodDoc, 
        Origen, 
        Destino, 
        Flujo, 
        Asunto, 
        Fecha, 
        CodDocRespuesta, 
        Estado, 
        Enlace
    FROM comunicaciones
    WHERE (Origen LIKE CONCAT('%', p_origen, '%') OR p_origen IS NULL)
      AND (Destino LIKE CONCAT('%', p_destino, '%') OR p_destino IS NULL)
      AND (Flujo LIKE CONCAT('%', p_flujo, '%') OR p_flujo IS NULL)
      AND (Estado LIKE CONCAT('%', p_estado, '%') OR p_estado IS NULL)
      AND (Fecha BETWEEN p_fecha_inicio AND p_fecha_fin OR p_fecha_inicio IS NULL OR p_fecha_fin IS NULL);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `buscar_proveedores` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "buscar_proveedores"(
    IN p_busqueda VARCHAR(100)
)
BEGIN
    SELECT 
        p.IdProveedor, 
        p.IdDepartamento, 
        p.Nombres, 
        p.Direccion, 
        p.Correo, 
        p.Telefono, 
        p.celular, 
        p.Ruc, 
        p.provincia, 
        p.distrito, 
        p.rubro, 
        p.estado,
        d.Descripcion
    FROM 
        proveedores p
    LEFT JOIN 
        departamentos d ON p.IdDepartamento = d.IdDepartamento
    WHERE
        (p_busqueda IS NULL OR p_busqueda = '') OR
        (
            CAST(p.IdProveedor AS CHAR) LIKE CONCAT(p_busqueda, '%') OR
            CAST(p.IdDepartamento AS CHAR) LIKE CONCAT(p_busqueda, '%') OR
            p.Nombres LIKE CONCAT('%', p_busqueda, '%') OR
            p.Telefono LIKE CONCAT('%', p_busqueda, '%') OR
            p.celular LIKE CONCAT('%', p_busqueda, '%') OR
            p.Ruc LIKE CONCAT('%', p_busqueda, '%')
        );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `cargar_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `cargar_categorias`()
BEGIN
    SELECT descripcion FROM categorias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `cargar_marcas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `cargar_marcas`()
BEGIN
    SELECT descripcion FROM marcas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `consulta_areas_cargos_tipos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `consulta_areas_cargos_tipos`(
    IN xArea VARCHAR(100),
    IN xCargo VARCHAR(100),
    IN xTipo VARCHAR(100)
)
BEGIN
    SELECT 
        a.IdArea AS Id_area, 
        c.IdCargo AS Id_cargo, 
        t.IdTipoEmpleado AS Id_tipo
    FROM 
        areas a, cargos c, tiposempleados t
    WHERE 
        a.Descripcion = xArea
        AND c.Descripcion = xCargo
        AND t.Descripcion = xTipo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `consulta_inst_facu_carr` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `consulta_inst_facu_carr`(
xIns VARCHAR(100),
xFac VARCHAR(100),
xCar VARCHAR(100)
)
BEGIN
	SELECT 
		i.IdInstitucionEducativa AS Id_ins, 
        f.IdFacultad AS Id_fac, 
        c.IdCarrera AS Id_car
    FROM institucioneseducativas i, facultades f, carreras c
    WHERE i.RazonSocial = xIns
    AND f.Descripcion = xFac
    AND c.Descripcion = xCar;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `deposito_actualizar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "deposito_actualizar"(
    IN p_IdDepositoBancario INT,
    IN p_IdBanco INT,
    IN p_FechaAbono DATE,
    IN p_MontoTotalDepositado DECIMAL(18,2),
    IN p_Moneda CHAR(3),
    IN p_TipoCambio DECIMAL(10,4),
    IN p_NumeroOperacion VARCHAR(100)
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SELECT COUNT(*) INTO v_existe
    FROM depositosbanco
    WHERE IdDepositoBancario = p_IdDepositoBancario;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El deposito indicado no existe.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM bancos
    WHERE IdBanco = p_IdBanco;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El banco indicado no existe.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM monedas
    WHERE CodigoMoneda = UPPER(TRIM(p_Moneda));

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La moneda indicada no existe.';
    END IF;

    IF p_MontoTotalDepositado IS NULL OR p_MontoTotalDepositado <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MontoTotalDepositado debe ser mayor que cero.';
    END IF;

    IF p_TipoCambio IS NOT NULL AND p_TipoCambio <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='TipoCambio debe ser NULL o mayor que cero.';
    END IF;

    START TRANSACTION;

    UPDATE depositosbanco
       SET IdBanco = p_IdBanco,
           FechaAbono = p_FechaAbono,
           MontoTotalDepositado = p_MontoTotalDepositado,
           Moneda = UPPER(TRIM(p_Moneda)),
           TipoCambio = p_TipoCambio,
           NumeroOperacion = NULLIF(TRIM(p_NumeroOperacion),'')
     WHERE IdDepositoBancario = p_IdDepositoBancario;

    COMMIT;

    SELECT *
    FROM depositosbanco
    WHERE IdDepositoBancario = p_IdDepositoBancario;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `deposito_eliminar_si_no_aplicado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "deposito_eliminar_si_no_aplicado"(
    IN p_IdDepositoBancario INT
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE v_aplicaciones INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SELECT COUNT(*) INTO v_existe
    FROM depositosbanco
    WHERE IdDepositoBancario = p_IdDepositoBancario;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El deposito indicado no existe.';
    END IF;

    SELECT COUNT(*) INTO v_aplicaciones
    FROM pagosfactura
    WHERE IdDepositoBancario = p_IdDepositoBancario;

    IF v_aplicaciones > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No se puede eliminar: el deposito ya tiene aplicaciones a facturas.';
    END IF;

    START TRANSACTION;

    DELETE FROM depositosbanco
    WHERE IdDepositoBancario = p_IdDepositoBancario;

    COMMIT;

    SELECT 'DEPOSITO_ELIMINADO' AS Resultado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `deposito_insertar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "deposito_insertar"(
    IN p_IdBanco INT,
    IN p_FechaAbono DATE,
    IN p_MontoTotalDepositado DECIMAL(18,2),
    IN p_Moneda CHAR(3),
    IN p_TipoCambio DECIMAL(10,4),
    IN p_NumeroOperacion VARCHAR(100)
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE v_id INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_IdBanco IS NULL OR p_FechaAbono IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Banco y FechaAbono son obligatorios.';
    END IF;

    IF p_MontoTotalDepositado IS NULL OR p_MontoTotalDepositado <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MontoTotalDepositado debe ser mayor que cero.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM bancos
    WHERE IdBanco = p_IdBanco;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El banco indicado no existe.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM monedas
    WHERE CodigoMoneda = UPPER(TRIM(p_Moneda));

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='La moneda indicada no existe.';
    END IF;

    IF p_TipoCambio IS NOT NULL AND p_TipoCambio <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='TipoCambio debe ser NULL o mayor que cero.';
    END IF;

    START TRANSACTION;

    INSERT INTO depositosbanco
    (
        IdBanco,
        FechaAbono,
        MontoTotalDepositado,
        Moneda,
        TipoCambio,
        NumeroOperacion
    )
    VALUES
    (
        p_IdBanco,
        p_FechaAbono,
        p_MontoTotalDepositado,
        UPPER(TRIM(p_Moneda)),
        p_TipoCambio,
        NULLIF(TRIM(p_NumeroOperacion),'')
    );

    SET v_id = LAST_INSERT_ID();

    COMMIT;

    SELECT v_id AS IdDepositoBancarioCreado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `deposito_saldo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "deposito_saldo"(
    IN p_IdDepositoBancario INT
)
BEGIN
    SELECT
        db.IdDepositoBancario,
        db.FechaAbono,
        db.MontoTotalDepositado,
        db.Moneda,
        ROUND(
            COALESCE(SUM(pf.MontoConsumidoDeposito),0),
            2
        ) AS MontoAplicadoDesdeDeposito,
        ROUND(
            db.MontoTotalDepositado
            - COALESCE(SUM(pf.MontoConsumidoDeposito),0),
            2
        ) AS SaldoDisponible
    FROM depositosbanco db
    LEFT JOIN pagosfactura pf
      ON pf.IdDepositoBancario = db.IdDepositoBancario
    WHERE db.IdDepositoBancario = p_IdDepositoBancario
    GROUP BY
        db.IdDepositoBancario,
        db.FechaAbono,
        db.MontoTotalDepositado,
        db.Moneda;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `detalle_actualizar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "detalle_actualizar"(
    IN p_IdComprobanteConcepto INT,
    IN p_ClasificacionServicio VARCHAR(150),
    IN p_Descripcion VARCHAR(2000),
    IN p_Cantidad DECIMAL(18,6),
    IN p_UnidadMedida VARCHAR(10),
    IN p_ValorUnitario DECIMAL(18,6)
)
BEGIN
    DECLARE v_IdComprobante INT;
    DECLARE v_dependencias INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET v_IdComprobante=NULL;

    SELECT IdComprobante INTO v_IdComprobante
    FROM comprobanteconceptos
    WHERE IdComprobanteConcepto=p_IdComprobanteConcepto
    LIMIT 1;

    IF v_IdComprobante IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='El detalle indicado no existe.';
    END IF;

    SELECT
        (SELECT COUNT(*) FROM pagosfactura WHERE IdComprobante=v_IdComprobante)
        +
        (SELECT COUNT(*) FROM notascredito WHERE IdComprobanteReferencia=v_IdComprobante)
    INTO v_dependencias;

    IF v_dependencias>0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No se puede modificar: la factura ya tiene pagos o notas de credito.';
    END IF;

    IF p_Cantidad IS NULL OR p_Cantidad<=0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Cantidad debe ser mayor que cero.';
    END IF;

    IF p_ValorUnitario IS NULL OR p_ValorUnitario<0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='ValorUnitario invalido.';
    END IF;

    START TRANSACTION;

    UPDATE comprobanteconceptos
       SET ClasificacionServicio=NULLIF(TRIM(p_ClasificacionServicio),''),
           Descripcion=TRIM(p_Descripcion),
           Cantidad=p_Cantidad,
           UnidadMedida=COALESCE(NULLIF(TRIM(p_UnidadMedida),''),'UNIDAD'),
           ValorUnitario=p_ValorUnitario
     WHERE IdComprobanteConcepto=p_IdComprobanteConcepto;

    UPDATE comprobantespago cp
       SET cp.ValorVenta=
       (
           SELECT ROUND(COALESCE(SUM(cc.Importe),0),2)
           FROM comprobanteconceptos cc
           WHERE cc.IdComprobante=v_IdComprobante
       )
     WHERE cp.IdComprobante=v_IdComprobante;

    COMMIT;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `detalle_eliminar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "detalle_eliminar"(
    IN p_IdComprobanteConcepto INT
)
BEGIN
    DECLARE v_IdComprobante INT;
    DECLARE v_dependencias INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET v_IdComprobante=NULL;

    SELECT IdComprobante INTO v_IdComprobante
    FROM comprobanteconceptos
    WHERE IdComprobanteConcepto=p_IdComprobanteConcepto
    LIMIT 1;

    IF v_IdComprobante IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='El detalle indicado no existe.';
    END IF;

    SELECT
        (SELECT COUNT(*) FROM pagosfactura WHERE IdComprobante=v_IdComprobante)
        +
        (SELECT COUNT(*) FROM notascredito WHERE IdComprobanteReferencia=v_IdComprobante)
    INTO v_dependencias;

    IF v_dependencias>0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No se puede eliminar el detalle: la factura ya tiene pagos o notas de credito.';
    END IF;

    START TRANSACTION;

    DELETE FROM comprobanteconceptos
    WHERE IdComprobanteConcepto=p_IdComprobanteConcepto;

    UPDATE comprobantespago cp
       SET cp.ValorVenta=
       (
           SELECT ROUND(COALESCE(SUM(cc.Importe),0),2)
           FROM comprobanteconceptos cc
           WHERE cc.IdComprobante=v_IdComprobante
       )
     WHERE cp.IdComprobante=v_IdComprobante;

    COMMIT;

    SELECT
        'DETALLE_ELIMINADO' AS Resultado,
        v_IdComprobante AS IdComprobante;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `detalle_insertar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "detalle_insertar"(
    IN p_IdComprobante INT,
    IN p_ClasificacionServicio VARCHAR(150),
    IN p_Descripcion VARCHAR(2000),
    IN p_Cantidad DECIMAL(18,6),
    IN p_UnidadMedida VARCHAR(10),
    IN p_ValorUnitario DECIMAL(18,6)
)
BEGIN
    DECLARE v_codigo CHAR(2);
    DECLARE v_orden SMALLINT UNSIGNED;
    DECLARE v_id INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET v_codigo=NULL;

    SELECT tc.CodigoSunat INTO v_codigo
    FROM comprobantespago cp
    JOIN tiposcomprobante tc
      ON tc.IdTipoComprobante=cp.IdTipoComprobante
    WHERE cp.IdComprobante=p_IdComprobante
    LIMIT 1;

    IF v_codigo IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='El comprobante indicado no existe.';
    END IF;

    IF v_codigo<>'01' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Los detalles operativos solo se insertan en FACTURAS tipo 01.';
    END IF;

    IF p_Descripcion IS NULL OR TRIM(p_Descripcion)='' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Descripcion es obligatoria.';
    END IF;

    IF p_Cantidad IS NULL OR p_Cantidad<=0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Cantidad debe ser mayor que cero.';
    END IF;

    IF p_ValorUnitario IS NULL OR p_ValorUnitario<0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='ValorUnitario debe ser cero o mayor.';
    END IF;

    START TRANSACTION;

    SELECT COALESCE(MAX(OrdenDetalle),0)+1
      INTO v_orden
    FROM comprobanteconceptos
    WHERE IdComprobante=p_IdComprobante;

    INSERT INTO comprobanteconceptos
    (
        IdComprobante,
        OrdenDetalle,
        ClasificacionServicio,
        Cantidad,
        UnidadMedida,
        Descripcion,
        ValorUnitario
    )
    VALUES
    (
        p_IdComprobante,
        v_orden,
        NULLIF(TRIM(p_ClasificacionServicio),''),
        p_Cantidad,
        COALESCE(NULLIF(TRIM(p_UnidadMedida),''),'UNIDAD'),
        TRIM(p_Descripcion),
        p_ValorUnitario
    );

    SET v_id=LAST_INSERT_ID();

    UPDATE comprobantespago cp
       SET cp.ValorVenta=
       (
           SELECT ROUND(COALESCE(SUM(cc.Importe),0),2)
           FROM comprobanteconceptos cc
           WHERE cc.IdComprobante=p_IdComprobante
       )
     WHERE cp.IdComprobante=p_IdComprobante;

    COMMIT;

    SELECT
        v_id AS IdComprobanteConceptoCreado,
        p_IdComprobante AS IdComprobante,
        v_orden AS OrdenDetalle;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_areas"(
    IN p_idarea INT
)
BEGIN
    DELETE FROM areas WHERE IdArea = p_idarea;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_articulos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_articulos"(
    IN p_IdArticulo INT
)
BEGIN
    DELETE FROM articulos WHERE IdArticulo = p_IdArticulo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_cabeceracomprobante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_cabeceracomprobante`(in xNumeroComprobante varchar (20))
BEGIN
delete from cabeceracomprobante 
where NumeroComprobante=xNumeroComprobante;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_cajachica` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_cajachica`(
IN p_IdCajaChica VARCHAR(10)
)
BEGIN
    DELETE FROM cajachica
    WHERE IdCajaChica = p_IdCajaChica;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_cargos"(
    IN p_id INT
)
BEGIN
    DELETE FROM cargos WHERE IdCargo = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_carreras` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_carreras"(
    IN xId VARCHAR(100) 
)
BEGIN
    DELETE FROM carreras WHERE IdCarrera = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_categorias"(
    IN p_id INT
)
BEGIN
    DELETE FROM categorias WHERE IdCategoria = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_comunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_comunicacion`(
parId int
)
BEGIN
delete from comunicaciones where IdComunicacion = parId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_contacto` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_contacto`(IN `xId` int)
BEGIN
delete from contactos  where IdContacto=xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_credencial` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_credencial"(
in xidcredencial varchar(10)
)
BEGIN
    DELETE FROM credenciales 
    WHERE IdCredencial = xidcredencial;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_cuenta` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_cuenta`(
	IN xId int
)
BEGIN
 DELETE FROM cuentasbancarias WHERE IdCuentaBancaria = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_departamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_departamentos"(
IN xId VARCHAR(100)
)
BEGIN
DELETE FROM departamentos WHERE IdDepartamento = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_empleados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_empleados`(
IN xId int
)
BEGIN
DELETE FROM empleados WHERE IdEmpleado= xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_facultades` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_facultades"(
IN xId VARCHAR(100)
)
BEGIN
DELETE FROM facultades WHERE IdFacultad = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_horario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_horario"(
IN xIdHorario INT
)
BEGIN
DELETE FROM horario WHERE idhorario = xIdHorario;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_instituciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_instituciones"(
    IN xId varchar(100)
)
BEGIN
    DELETE FROM institucioneseducativas
    WHERE IdInstitucionEducativa = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_menuaperfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_menuaperfil"(
    IN p_codperfil CHAR(2),
    IN p_codmenu VARCHAR(4)
)
BEGIN
    DELETE FROM segmenuxperfil
    WHERE codperfil = p_codperfil
      AND codmenu = p_codmenu
      AND codmodulo = '01';
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_modulo"(
IN `xId` int
)
BEGIN
DELETE FROM modulos WHERE IdModulo= xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_perfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_perfil"(IN p_codperfil VARCHAR(2), IN p_codmodulo VARCHAR(2))
BEGIN
    DELETE FROM segperfil
    WHERE codperfil = p_codperfil AND codmodulo = p_codmodulo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_periodos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_periodos"(
IN xId varchar(100)
)
BEGIN
DELETE FROM periodos WHERE IdPeriodo = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_proveedores` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_proveedores"(
    IN xIdProveedor INT
)
BEGIN
    DELETE FROM proveedores
    WHERE IdProveedor = xIdProveedor;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_recibo_honorario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_recibo_honorario`(
IN xId int
)
BEGIN
	DELETE FROM reciboshonorarios WHERE IdReciboHonorario = xId  ;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_tipodocumento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_tipodocumento`(IN `xId` int)
BEGIN
DELETE FROM tiposdocumentos WHERE IdTipoDocumento= xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_tipoempleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_tipoempleado"(
	IN p_id INT
)
BEGIN
    DELETE FROM tiposempleados WHERE IdTipoEmpleado = p_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_transferencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_transferencia"(
    IN pIdTransferenciaBancaria INT
)
BEGIN
    DELETE FROM transferenciasbancarias WHERE IdTransferenciaBancaria = pIdTransferenciaBancaria;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_usuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "eliminar_usuario"(
    IN p_IdUsuario INT
)
BEGIN
    -- Eliminar la asignación del perfil del usuario
    DELETE FROM segusuarioxperfil WHERE nombreusuario = (SELECT username FROM usuarios WHERE IdUsuario = p_IdUsuario);
    
    -- Eliminar el usuario de la tabla 'usuarios'
    DELETE FROM usuarios WHERE IdUsuario = p_IdUsuario;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `eliminar_viaticos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `eliminar_viaticos`(
IN xId INT
)
BEGIN
DELETE FROM viaticos WHERE IdViatico = xId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `factura_actualizar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "factura_actualizar"(
    IN p_IdComprobante INT,
    IN p_IdEmpresaEmisora INT,
    IN p_IdContratante INT,
    IN p_IdDireccion INT,
    IN p_IdProyecto INT,
    IN p_IdContratoProyecto INT,
    IN p_Serie VARCHAR(10),
    IN p_Correlativo VARCHAR(20),
    IN p_FechaEmision DATE,
    IN p_HoraEmision TIME,
    IN p_TasaIGV DECIMAL(5,2),
    IN p_Moneda CHAR(3),
    IN p_TipoCambio DECIMAL(10,4),
    IN p_CondicionPago VARCHAR(10),
    IN p_Observacion VARCHAR(1000),
    IN p_HipervinculoComprobante VARCHAR(1000)
)
BEGIN
    DECLARE v_codigo CHAR(2);
    DECLARE v_dependencias INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET v_codigo=NULL;

    SELECT tc.CodigoSunat INTO v_codigo
    FROM comprobantespago cp
    JOIN tiposcomprobante tc
      ON tc.IdTipoComprobante=cp.IdTipoComprobante
    WHERE cp.IdComprobante=p_IdComprobante
    LIMIT 1;

    IF v_codigo IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='La factura indicada no existe.';
    END IF;

    IF v_codigo<>'01' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Este procedure solo actualiza FACTURAS tipo 01.';
    END IF;

    SELECT
        (SELECT COUNT(*) FROM pagosfactura WHERE IdComprobante=p_IdComprobante)
        +
        (SELECT COUNT(*) FROM notascredito WHERE IdComprobanteReferencia=p_IdComprobante)
    INTO v_dependencias;

    IF v_dependencias>0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No se puede modificar la cabecera: la factura ya tiene pagos o notas de credito.';
    END IF;

    START TRANSACTION;

    UPDATE comprobantespago
       SET IdEmpresaEmisora=p_IdEmpresaEmisora,
           IdContratante=p_IdContratante,
           IdDireccion=p_IdDireccion,
           IdProyecto=p_IdProyecto,
           IdContratoProyecto=p_IdContratoProyecto,
           Serie=UPPER(TRIM(p_Serie)),
           Correlativo=TRIM(p_Correlativo),
           FechaEmision=p_FechaEmision,
           HoraEmision=p_HoraEmision,
           TasaIGV=COALESCE(p_TasaIGV,18.00),
           Moneda=UPPER(TRIM(p_Moneda)),
           TipoCambio=p_TipoCambio,
           CondicionPago=NULLIF(UPPER(TRIM(p_CondicionPago)),''),
           Observacion=NULLIF(TRIM(p_Observacion),''),
           HipervinculoComprobante=NULLIF(TRIM(p_HipervinculoComprobante),'')
     WHERE IdComprobante=p_IdComprobante;

    COMMIT;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `factura_insertar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "factura_insertar"(
    IN p_IdEmpresaEmisora INT,
    IN p_IdContratante INT,
    IN p_IdDireccion INT,
    IN p_IdProyecto INT,
    IN p_IdContratoProyecto INT,
    IN p_Serie VARCHAR(10),
    IN p_Correlativo VARCHAR(20),
    IN p_FechaEmision DATE,
    IN p_HoraEmision TIME,
    IN p_TasaIGV DECIMAL(5,2),
    IN p_Moneda CHAR(3),
    IN p_TipoCambio DECIMAL(10,4),
    IN p_CondicionPago VARCHAR(10),
    IN p_Observacion VARCHAR(1000),
    IN p_HipervinculoComprobante VARCHAR(1000)
)
BEGIN
    DECLARE v_tipo INT;
    DECLARE v_existe INT DEFAULT 0;
    DECLARE v_id INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_IdContratante IS NULL
       OR p_Serie IS NULL OR TRIM(p_Serie)=''
       OR p_Correlativo IS NULL OR TRIM(p_Correlativo)=''
       OR p_FechaEmision IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='Contratante, Serie, Correlativo y FechaEmision son obligatorios.';
    END IF;

    SELECT IdTipoComprobante INTO v_tipo
    FROM tiposcomprobante
    WHERE CodigoSunat='01'
    LIMIT 1;

    IF v_tipo IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No existe tipo de comprobante SUNAT 01.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM contratantes
    WHERE IdContratante=p_IdContratante;

    IF v_existe<>1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='El contratante indicado no existe.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM monedas
    WHERE CodigoMoneda=UPPER(TRIM(p_Moneda));

    IF v_existe<>1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='La moneda indicada no existe.';
    END IF;

    IF p_TasaIGV IS NOT NULL AND (p_TasaIGV<0 OR p_TasaIGV>100) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='TasaIGV fuera de rango.';
    END IF;

    START TRANSACTION;

    INSERT INTO comprobantespago
    (
        IdEmpresaEmisora,
        IdContratante,
        IdDireccion,
        IdProyecto,
        IdTipoComprobante,
        IdContratoProyecto,
        Serie,
        Correlativo,
        FechaEmision,
        HoraEmision,
        ValorVenta,
        TasaIGV,
        Moneda,
        TipoCambio,
        CondicionPago,
        Observacion,
        HipervinculoComprobante
    )
    VALUES
    (
        p_IdEmpresaEmisora,
        p_IdContratante,
        p_IdDireccion,
        p_IdProyecto,
        v_tipo,
        p_IdContratoProyecto,
        UPPER(TRIM(p_Serie)),
        TRIM(p_Correlativo),
        p_FechaEmision,
        p_HoraEmision,
        0.00,
        COALESCE(p_TasaIGV,18.00),
        UPPER(TRIM(p_Moneda)),
        p_TipoCambio,
        NULLIF(UPPER(TRIM(p_CondicionPago)),''),
        NULLIF(TRIM(p_Observacion),''),
        NULLIF(TRIM(p_HipervinculoComprobante),'')
    );

    SET v_id=LAST_INSERT_ID();

    COMMIT;

    SELECT v_id AS IdComprobanteCreado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `filtrar_articulos_por_categoria` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "filtrar_articulos_por_categoria"(
    IN p_id_filtro INT
)
BEGIN
    SELECT 
        a.IdArticulo, 
        a.descripcion AS Articulo,
        a.cantidad, 
        c.Descripcion AS Categoria
    FROM 
        gmingenieros.articulos a
    INNER JOIN 
        gmingenieros.categorias c ON a.IdCategoria = c.IdCategoria
    WHERE 
        c.IdCategoria = p_id_filtro
    ORDER BY 
        a.descripcion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `filtrar_empleados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "filtrar_empleados"(IN filtro VARCHAR(100))
BEGIN
    SELECT 
        e.IdEmpleado,
        e.Apellidos,
        e.Nombres,
        e.FechaNacimiento,
        e.Correo,
        e.Dni,
        e.Celular,
        e.Distrito,
        e.Direccion,
        a.Nombre AS Area,
        c.Nombre AS Cargo,
        t.Nombre AS TipoEmpleado
    FROM empleados e
    JOIN areas a ON e.IdArea = a.IdArea
    JOIN cargos c ON e.IdCargo = c.IdCargo
    JOIN tipo_empleado t ON e.IdTipoEmpleado = t.IdTipo
    WHERE e.Correo    LIKE CONCAT('%', filtro, '%')
       OR e.Dni       LIKE CONCAT('%', filtro, '%')
       OR e.Nombres   LIKE CONCAT('%', filtro, '%')
       OR e.Apellidos LIKE CONCAT('%', filtro, '%')
       OR e.Celular   LIKE CONCAT('%', filtro, '%');
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `GenerarReporte` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "GenerarReporte"(IN xTipoFiltro INT)
BEGIN
    -- Usamos los nombres exactos de tu imagen: IdEmpleado, Apellidos, Nombres
    SELECT 
        e.`IdEmpleado` AS `ITEM`, 
        CONCAT(e.`Apellidos`, ', ', e.`Nombres`) AS `APELLIDOS Y NOMBRES`, 
        e.`IdCargo` AS `CARGO (ID)`, -- Usamos el ID porque la columna 'cargo' no existe como texto
        e.`IdArea` AS `ÁREA (ID)`,   -- Usamos el ID porque la columna 'area' no existe como texto
        
        -- Datos de la tabla de reportes
        r.`FECHA .J`, r.`ENTRADA .J`, r.`SALIDA .J`, r.`ACTIVIDAD .J`,
        r.`FECHA .V`, r.`ENTRADA .V`, r.`SALIDA .V`, r.`ACTIVIDAD .V`,
        r.`FECHA .S`, r.`ENTRADA .S`, r.`SALIDA .S`, r.`ACTIVIDAD .S`,
        r.`FECHA .L`, r.`ENTRADA .L`, r.`SALIDA .L`, r.`ACTIVIDAD .L`,
        r.`FECHA .M`, r.`ENTRADA .M`, r.`SALIDA .M`, r.`ACTIVIDAD .M`,
        r.`FECHA .Mi`, r.`ENTRADA .Mi`, r.`SALIDA .Mi`, r.`ACTIVIDAD .Mi`
        
    FROM `empleados` AS e 
    LEFT JOIN `reporte_semanal` AS r ON e.`IdEmpleado` = r.`ITEM` 
    
    WHERE (xTipoFiltro = 0 OR e.`IdEmpleado` = xTipoFiltro)
    ORDER BY e.`IdEmpleado` ASC;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `generar_codigo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "generar_codigo"(
    IN p_tabla VARCHAR(50),    -- Nombre de la tabla (ej. 'modulos')
    IN p_campo_id VARCHAR(50), -- Nombre del campo ID (ej. 'IdModulo')
    OUT p_codigo INT           -- Solo el ID numérico (ej. 6)
)
BEGIN
    DECLARE next_id INT;

    -- Obtener el máximo valor actual del ID
    SET @sql_query = CONCAT('SELECT MAX(', p_campo_id, ') INTO @next_id FROM ', p_tabla);

    PREPARE stmt FROM @sql_query;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;

    -- Si la tabla está vacía, comenzar desde 0
    IF @next_id IS NULL THEN
        SET @next_id = 0;
    END IF;

    -- Siguiente ID
    SET next_id = @next_id + 1;

    -- Retornar solo el número como resultado
    SET p_codigo = next_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `generar_codigocomunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `generar_codigocomunicacion`()
BEGIN
    -- Obtener el máximo ID existente
    SET @max_id = (SELECT COALESCE(MAX(CAST(idComunicacion AS SIGNED)), 0) FROM comunicaciones);
    
    -- Generar el siguiente ID (numérico)
    SELECT @max_id + 1 AS nuevo_id;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `generar_codigoentero` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `generar_codigoentero`(in tabla varchar(200),out codigo_generado int)
BEGIN

	
set @querydinamico = '';
    set @columnaId = '';
    set @querydinamico = concat('select column_name into @columnaId from information_schema.statistics  where table_schema = ',
    '"gmingenieros"', ' and table_name=', '"',tabla,'"', ' and index_name=', '"primary"');
    
    PREPARE stmt FROM @querydinamico;
    EXECUTE stmt;
    DEALLOCATE PREPARE stmt;
    
    
    /*
	set @cantidadregistros = 0;
    set @querycantregistros = '';
    set @querycantregistros = concat('select count(', @columnaId, ') into  @cantidadregistros  from ', @tabla, ' limit 1');
    prepare stmt from  @querycantregistros;
    execute stmt;
    deallocate prepare stmt;
    select @cantidadregistros;
    */
    set @correlativo = 0;
    set @querycorrelativo = '';
    set @querysiguientecorrelativo = concat('select (ifnull(max(', @columnaId, '),0) + 1 ) into @correlativo  from ', tabla, ' limit 1');
    prepare stmt from  @querysiguientecorrelativo;
    execute stmt;
    deallocate prepare stmt;    
	
    
    
    set codigo_generado = @correlativo;
    /*set codigo_generado =  @correlativo;*/
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `generar_codigoenterocontactos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `generar_codigoenterocontactos`(out codigo_generado int  )
BEGIN
	set @cantidadregistros = 0;
    set @cantidadregistros = (select count(IdContacto) from contactos limit 1);
    set @correlativo = 0;
    if(@cantidadregistros  = 0) then
		set @correlativo = 1;
        else
        set @correlativo =  (select  isnull(max(IdContacto)) + 1 from contactos limit 1);
    End if;
    set codigo_generado =  @correlativo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `generar_detalle_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `generar_detalle_asistencia`()
BEGIN
-- Generar el detalle a partir de las asistencias existentes
INSERT INTO detalles_asistencia (IdAsistencia, IdEmpleado, Fecha, Hora_entrada, Hora_salida, Duracion)
	SELECT 
	  MIN(a.Idasistencia) AS Id_asistencia,
	  e.Idempleado AS Id_empleado,
	  a.Fecha,
	  CASE 
		WHEN COUNT(*) > 1 THEN MIN(a.Hora) 
		ELSE MIN(a.Hora)
	  END AS Entrada,
	  CASE 
		WHEN COUNT(*) > 1 THEN MAX(a.Hora) 
		ELSE NULL
	  END AS Salida,
	  TIMEDIFF(
		CASE 
		  WHEN COUNT(*) > 1 THEN MAX(a.Hora) 
		  ELSE NULL
		END,
		CASE 
		  WHEN COUNT(*) > 1 THEN MIN(a.Hora) 
		  ELSE MIN(a.Hora)
		END
	  ) AS Duracion
	FROM asistencias a 
	left JOIN empleados e ON a.Dni = e.Dni
	WHERE a.Procesado = 'N'
	GROUP BY e.idempleado, a.Fecha;

	-- Actualiza los registros procesados
	UPDATE asistencias SET Procesado = 'S' WHERE Procesado = 'N';
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_areas"(
    IN p_descripcion VARCHAR(100)
)
BEGIN
    -- Insertar la nueva área en la tabla
    INSERT INTO areas (descripcion) VALUES (p_descripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_articulos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_articulos"(
    IN p_Id INT, 
    IN p_IdCategoria INT,
    IN p_IdMarca INT,
    IN p_caracteristicas VARCHAR(400),
    IN p_descripcion VARCHAR(400),
    IN p_Cantidad DECIMAL(10,2)
)
BEGIN
    INSERT INTO articulos (IdArticulo, IdCategoria, IdMarca, caracteristicas, descripcion, cantidad)
    VALUES (p_Id, p_IdCategoria, p_IdMarca, p_caracteristicas, p_descripcion, p_Cantidad);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_asistencia`(
IN xDni CHAR(8),
IN xFecha CHAR(10),
IN xHora CHAR(8)
)
BEGIN
	INSERT INTO asistencias (Dni, Fecha, Hora) VALUES (xDni, STR_TO_DATE(xFecha, '%d/%m/%Y'), xHora);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_cabeceracomprobante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_cabeceracomprobante`(in xNumeroComprobante varchar(20), in xFechaEmision varchar (10), 
in xFechaVencimiento varchar (10),in xSubTotal decimal (18,2), 
in xIgv decimal(18,2), in xTotal decimal(18,2), 
in xIdProveedores int,in xIdTipoDocumento int)
BEGIN
insert into cabeceracomprobante (NumeroComprobante, FechaEmision, FechaVencimiento, SubTotal, Igv, Total, IdProveedores, IdTipoDocumento) 
 values (xNumeroComprobante,STR_TO_DATE(xFechaEmision, '%d/%m/%Y'),
 STR_TO_DATE(xFechaVencimiento, '%d/%m/%Y'), xSubTotal, xIgv, xTotal,xIdProveedores,
 xIdTipoDocumento);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_cajachica` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_cajachica`(
    IN p_IdCajaChica VARCHAR(10),
    IN p_IdTransferenciaBancaria VARCHAR(10),
    IN p_Fecha DATE,
    IN p_Descripcion VARCHAR(255),
    IN p_Entrada FLOAT,
    IN p_Salida FLOAT,
    IN p_Saldo FLOAT
)
BEGIN
    INSERT INTO cajachica (
        IdCajaChica,
        IdTransferenciaBancaria,
        Fecha,
        Descripcion,
        Entrada,
        Salida,
        Saldo
    ) VALUES (
        p_IdCajaChica,
        p_IdTransferenciaBancaria,
        p_Fecha,
        p_Descripcion,
        p_Entrada,
        p_Salida,
        p_Saldo
    );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_cargos"(
    IN p_descripcion VARCHAR(100),
    OUT p_id INT
)
BEGIN
    INSERT INTO cargos (Descripcion) VALUES (p_descripcion);
    SET p_id = LAST_INSERT_ID();
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_carreras` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_carreras"(
    IN xDescripcion VARCHAR(100)
)
BEGIN
    INSERT INTO carreras ( descripcion) VALUES ( xDescripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_categorias"(
    IN p_descripcion VARCHAR(100),
    OUT p_id INT
)
BEGIN
    -- Insertar nueva categoria (IdCategoria se auto incrementa)
    INSERT INTO categorias (Descripcion) VALUES (p_descripcion);

    -- Retornar el IdCategoria generado
    SET p_id = LAST_INSERT_ID();
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_comunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_comunicacion`(
in parIdPeriodo int, 
in parNomProy varchar(100), 
in parTipo varchar(100), 
in parCodDoc varchar(100), 
in parOrigen varchar(100), 
in parDestino varchar(100), 
in parFlujo varchar(100),
in parAsunto varchar(100), 
in parFecha date, 
in parCodDocRespuesta varchar(100), 
in parEstado varchar(100), 
in parEnlace varchar(100) )
BEGIN
    INSERT INTO comunicaciones (
        IdPeriodo, NombreProyecto, Tipo, CodDoc, Origen, Destino, Flujo, Asunto,
        Fecha, CodDocRespuesta, estado, Enlace
    ) VALUES (
        parIdPeriodo, parNomProy, parTipo, parCodDoc, parOrigen, parDestino, parFlujo,
        parAsunto, parFecha, parCodDocRespuesta, parEstado, parEnlace
    );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_contactos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_contactos"(
    IN `xNombre` VARCHAR(100), 
    IN `xFechaNacimiento` VARCHAR(10), 
    IN `xPersonasRelacionadas` VARCHAR(100), 
    IN `xEmpresa` VARCHAR(100),
    IN `xCuentas` VARCHAR(100),
    IN `xClave` VARCHAR(100), 
    IN `xCargo` VARCHAR(100), 
    IN `xCorreo` VARCHAR(100), 
    IN `xTelefono` CHAR(9), 
    IN `xDepartamento` VARCHAR(100), 
    IN `xDireccion` VARCHAR(100), 
    IN `xNotas` VARCHAR(200)
)
BEGIN
    INSERT INTO contactos(
        Nombre, FechaNacimiento, PersonasRelacionadas, Empresa, 
        Cuentas, Clave, Cargo, Correo, Telefono, 
        Departamento, Direccion, Notas
    )
    VALUES (
        xNombre, xFechaNacimiento, xPersonasRelacionadas, xEmpresa, 
        xCuentas, xClave, xCargo, xCorreo, xTelefono, 
        xDepartamento, xDireccion, xNotas
    );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_contratoxproyectos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_contratoxproyectos`(in xIdContratoProyecto int, 
in xIdProyecto int,
in xNroDocumentoProyecto varchar(100), 
in xIdContratante1 int, 
in xFechaInicio date, 
in xFechaFin date, 
in xImporteTotal decimal(18,2), 
in xEstado char(1), 
in xObservacion varchar(200) )
BEGIN
insert into contratosdeproyectos(IdContratoProyecto,
IdProyecto, 
NroDocumentoProyecto, 
IdContratante1, 
FechaInicio, 
FechaFin, 
ImporteTotal, 
Estado, 
Observacion)
values (xIdContratoProyecto, 
xIdProyecto,  
xNroDocumentoProyecto, 
xIdContratante1, 
xFechaInicio, 
xFechaFin, 
xImporteTotal, 
xEstado, 
xObservacion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_contratoxproyectos_v2` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_contratoxproyectos_v2"(
    IN xIdProyecto INT,
    IN xNroDocumentoProyecto VARCHAR(150),
    IN xIdContratante INT,
    IN xFechaInicio DATE,
    IN xFechaFin DATE,
    IN xImporteTotal DECIMAL(18,2),
    IN xMoneda CHAR(3),
    IN xEstado CHAR(1),
    IN xObservacion VARCHAR(500),
    IN xIdContratoPadre INT,
    IN xTipoContrato VARCHAR(20)
)
BEGIN
    INSERT INTO contratosdeproyectos
    (
        IdProyecto,
        NroDocumentoProyecto,
        IdContratante1,
        FechaInicio,
        FechaFin,
        ImporteTotal,
        Moneda,
        Estado,
        Observacion,
        IdContratoPadre,
        TipoContrato
    )
    VALUES
    (
        xIdProyecto,
        NULLIF(TRIM(xNroDocumentoProyecto), ''),
        xIdContratante,
        xFechaInicio,
        xFechaFin,
        xImporteTotal,
        UPPER(COALESCE(NULLIF(TRIM(xMoneda), ''), 'PEN')),
        UPPER(COALESCE(NULLIF(TRIM(xEstado), ''), 'A')),
        NULLIF(TRIM(xObservacion), ''),
        xIdContratoPadre,
        UPPER(COALESCE(NULLIF(TRIM(xTipoContrato), ''), 'PRINCIPAL'))
    );

    SELECT LAST_INSERT_ID() AS IdContratoProyecto;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_credencial` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_credencial"( 
    IN xCorreo VARCHAR(200),
    IN xClave VARCHAR(200),
    IN xAlias VARCHAR(100),
    IN xDescripcion VARCHAR(200)
)
BEGIN
    -- Insertar los datos
    INSERT INTO credenciales (correo, clave, alias, descripcion, fechacreacion, fechaactualizacion)
    VALUES (xCorreo, xClave, xAlias, xDescripcion, CONVERT_TZ(NOW(), '+00:00', '-05:00'), CONVERT_TZ(NOW(), '+00:00', '-05:00'));
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_cuenta` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_cuenta`(
	IN xId INT,
    IN xTipoPropietario CHAR(20),
    IN xNombres VARCHAR(50),
    IN xBanco INT,
	IN xCCC VARCHAR(50),
    IN xCCI VARCHAR(50),
    IN xTipoMoneda CHAR(10)
)
BEGIN
	INSERT INTO cuentasbancarias (
        IdCuentaBancaria, TipoPropietario, Nombres, IdBanco,
        NroCuenta, NroCuentaInterbancaria, TipoMoneda)
    VALUES (
        xId, xTipoPropietario, xNombres, xBanco,
        xCCC, xCCI, xTipoMoneda);
    
    UPDATE cuentasbancarias
SET FechaCreacion = CURDATE()  
WHERE IdCuentaBancaria = xId;

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_datos_academicos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_datos_academicos`(
In xDni CHAR(8),
IN xIdIns int,
IN xIdFac int,
IN xIdCar int,
IN xCic VARCHAR(20),
IN xCodEs VARCHAR(20)
)
BEGIN
	UPDATE empleados
    SET 
    IdInstitucionEducativa = xIdIns, 
    IdFacultad = xIdFac, 
    IdCarrera = xIdCar, 
    Ciclo = xCic, 
    CodigoEstudiante = xCodEs
    WHERE Dni = xDni;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_datos_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_datos_empleado"(
    IN xId INT, 
    IN xApellidos VARCHAR(100), 
    IN xNombres VARCHAR(100), 
    IN xFechaNacimiento VARCHAR(10), 
    IN xCorreo VARCHAR(100), 
    IN xDni CHAR(8), 
    IN xCelular CHAR(9), 
    IN xDistrito VARCHAR(50), 
    IN xDireccion VARCHAR(100), 
    IN xIdArea INT, 
    IN xIdCargo INT, 
    IN xIdTipoEmpleado INT
)
BEGIN
    INSERT INTO empleados (IdEmpleado, Apellidos, Nombres, FechaNacimiento, Correo, Dni, Celular, Distrito, Direccion, IdArea, IdCargo, IdTipoEmpleado)
    VALUES (xId, xApellidos, xNombres, STR_TO_DATE(xFechaNacimiento, '%d/%m/%Y'), xCorreo, xDni, xCelular, xDistrito, xDireccion, xIdArea, xIdCargo, xIdTipoEmpleado)
    ON DUPLICATE KEY UPDATE
        Apellidos = VALUES(Apellidos),
        Nombres = VALUES(Nombres),
        FechaNacimiento = VALUES(FechaNacimiento),
        Correo = VALUES(Correo),
        Dni = VALUES(Dni),
        Celular = VALUES(Celular),
        Distrito = VALUES(Distrito),
        Direccion = VALUES(Direccion),
        IdArea = VALUES(IdArea),
        IdCargo = VALUES(IdCargo),
        IdTipoEmpleado = VALUES(IdTipoEmpleado);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_departamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_departamentos"(
IN xId int,
IN xDescripcion VARCHAR(100)
)
BEGIN
INSERT INTO departamentos(IdDepartamento, Descripcion)  
VALUES (xId, xDescripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_empleado`(
IN xId int, IN xApellidos VARCHAR(100), IN xNombres VARCHAR(100), IN xFechaNacimiento DATE, IN xCorreo VARCHAR(100), IN xDni CHAR(8), IN xCelular CHAR(9), IN xDireccion VARCHAR(100), IN xCodigoEstudiante VARCHAR(100), IN xIdCarrera int, IN xIdCiclo int, IN xIdInstitucionEducativa int, IN xIdArea int, IN xIdFacultad int, IN xIdTipoEmpleado int, IN xIdCargo int
)
BEGIN
INSERT INTO empleados VALUES(xId, xApellidos, xNombres, xFechaNacimiento, xCorreo, xDni, xCelular, xDireccion, xCodigoEstudiante, xIdCarrera, xIdCiclo, xIdInstitucionEducativa, xIdArea, xIdFacultad, xIdTipoEmpleado, xIdCargo);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_facultades` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_facultades"(
    IN p_Descripcion VARCHAR(100)
)
BEGIN
    INSERT INTO facultades (Descripcion) 
    VALUES (p_Descripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_horario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_horario"(
	IN xDni CHAR(8),
    IN xNombre_Apellidos VARCHAR(200), 
    IN xIdCarrera INT,
	IN xCelular CHAR(9),
	IN xLunes_he VARCHAR(5),
	IN xLunes_hs VARCHAR(5),
	IN xMartes_he VARCHAR(5),
	IN xMartes_hs VARCHAR(5),
	IN xMiercoles_he VARCHAR(5),
	IN xMiercoles_hs VARCHAR(5),
	IN xJueves_he VARCHAR(5),
	IN xJueves_hs VARCHAR(5),
	IN xViernes_he VARCHAR(5),
	IN xViernes_hs VARCHAR(5),
	IN xSabado_he VARCHAR(5),
	IN xSabado_hs VARCHAR(5),
	IN xDomingo_he VARCHAR(5),
	IN xDomingo_hs VARCHAR(5)
)
BEGIN
INSERT INTO horario(
	dni, celular,
    nombre_apellidos, 
	idcarrera,
	lunes_he, lunes_hs,
	martes_he, martes_hs,
	miercoles_he, miercoles_hs,
	jueves_he, jueves_hs,
	viernes_he, viernes_hs,
	sabado_he, sabado_hs,
	domingo_he, domingo_hs
)
VALUES(
	xDni, xCelular,
    xNombre_Apellidos, 
    xIdCarrera,
	xLunes_he, xLunes_hs,
	xMartes_he, xMartes_hs,
	xMiercoles_he, xMiercoles_hs,
	xJueves_he, xJueves_hs,
	xViernes_he, xViernes_hs,
	xSabado_he, xSabado_hs,
	xDomingo_he, xDomingo_hs
);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_instituciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_instituciones"(
    IN xRuc VARCHAR(20),
    IN xRazonSocial VARCHAR(100),
    IN xDireccion VARCHAR(200),
    IN xSede VARCHAR(100)
)
BEGIN
    INSERT INTO institucioneseducativas (Ruc, RazonSocial, Direccion, Sede) 
    VALUES (xRuc, xRazonSocial, xDireccion, xSede)
    ON DUPLICATE KEY UPDATE
        RazonSocial = VALUES(RazonSocial),
        Direccion = VALUES(Direccion),
        Sede = VALUES(Sede);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_menuaperfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_menuaperfil"(
    IN p_codperfil CHAR(2),
    IN p_codmenu VARCHAR(4)
)
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM segmenuxperfil
        WHERE codperfil = p_codperfil AND codmenu = p_codmenu AND codmodulo = '01'
    ) THEN
        INSERT INTO segmenuxperfil (codperfil, codmenu, codmodulo)
        VALUES (p_codperfil, p_codmenu, '01');
    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_modulo"(
IN `xId` int, 
IN `xDescripcion` VARCHAR(100)
)
BEGIN
INSERT INTO modulos VALUES ( xId, xDescripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_perfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_perfil"(IN p_codperfil VARCHAR(2), IN p_nomperfil VARCHAR(100), IN p_codmodulo VARCHAR(2))
BEGIN
    INSERT INTO segperfil (codperfil, nomperfil, codmodulo)
    VALUES (p_codperfil, p_nomperfil, p_codmodulo);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_periodos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_periodos"(
    IN xId INT,
    IN xMes INT,
    IN xDescripcion VARCHAR(100)
)
BEGIN
    DECLARE anio INT DEFAULT 2025;

    INSERT INTO periodos (IdPeriodo, Mes, Anio, descripcion, Alias)
    VALUES (
        xId,
        xMes,
        anio,
        xDescripcion,
        CONCAT(LPAD(xMes, 2, '0'), anio)
    );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_proveedores` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_proveedores"(
    IN XIdUbigeo CHAR(6),
    IN XNombres VARCHAR(100),
    IN XDireccion VARCHAR(150),
    IN XCorreo VARCHAR(100),
    IN XTelefono VARCHAR(15),
    IN XCelular VARCHAR(15),
    IN XRuc CHAR(11),
    IN Xidrubro VARCHAR(100),
    IN XEstado VARCHAR(20)
)
BEGIN
    INSERT INTO proveedores (idUbigeo, Nombres, Direccion, Correo, Telefono, Celular, Ruc, idrubro, Estado)
    VALUES (XIdUbigeo, XNombres, XDireccion, XCorreo, XTelefono, XCelular, XRuc, Xidrubro, XEstado)
    ON DUPLICATE KEY UPDATE
        idUbigeo = VALUES(idUbigeo),
        Nombres = VALUES(Nombres),
        Direccion = VALUES(Direccion),
        Correo = VALUES(Correo),
        Telefono = VALUES(Telefono),
        Celular = VALUES(Celular),
        idrubro = VALUES(idrubro),
        Estado = VALUES(Estado);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_proyectoxobjetoestudio` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_proyectoxobjetoestudio`(in xidproyecto int, in xidobjetoestudio int, in xestado varchar(1))
BEGIN
	insert into proyectoxobjetoestudio (idproyecto, idobjetoestudio, estado) values (xidproyecto, xidproyecto, xestado);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_recibo_honorario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_recibo_honorario"(
    IN xNroRecibo VARCHAR(20),
    IN xRuc CHAR(11),
    IN xNombres VARCHAR(100),
    IN xApellidos VARCHAR(100),
    IN xDistrito VARCHAR(50),
    IN xDireccion VARCHAR(100),
    IN xFormaPago VARCHAR(50),
    IN xConcepto VARCHAR(100),
    IN xImporteNeto DECIMAL(18, 2),
    IN xRetencionIr DECIMAL(18, 2),
    IN xImporteTotal DECIMAL(18, 2),
    IN xFechaEmision DATE 
)
BEGIN
	INSERT INTO reciboshonorarios(
        NroRecibo,
        Ruc,
        Nombres,
        Apellidos,
        Distrito,
        Direccion,
        FormaPago,
        Concepto,
        ImporteNeto,
        RetencionIr,
        ImporteTotal,
        FechaEmision
    ) VALUES (
        xNroRecibo,
        xRuc,
        xNombres,
        xApellidos,
        xDistrito,
        xDireccion,
        xFormaPago,
        xConcepto,
        xImporteNeto,
        xRetencionIr,
        xImporteTotal,
        xFechaEmision 
    );
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_tipodocumento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_tipodocumento`(IN `xId` int, IN `xIdModulo` int,
IN `xDescripcion` VARCHAR(100))
BEGIN
INSERT INTO tiposdocumentos VALUES (xId, xIdModulo, xDescripcion);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_tipoempleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_tipoempleado"(
    IN p_descripcion VARCHAR(100),
    OUT p_id INT
)
BEGIN
    -- Insertar el nuevo tipo de empleado
    INSERT INTO tiposempleados (Descripcion) VALUES (p_descripcion);

    -- Retornar el ID generado
    SET p_id = LAST_INSERT_ID();
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_transferencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_transferencia"(
    IN pIdPeriodo INT,
    IN pNroOperacion VARCHAR(20),
    IN pCuentaOrigen INT,
    IN pCuentaDestino INT,
    IN pFecha DATE
)
BEGIN
    INSERT INTO transferenciasbancarias (IdPeriodo, NroOperacion, CuentaOrigen, CuentaDestino, Fecha)
    VALUES (pIdPeriodo, pNroOperacion, pCuentaOrigen, pCuentaDestino, pFecha);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_usuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "insertar_usuario"(
    IN p_username VARCHAR(100), 
    IN p_pass VARCHAR(100), 
    IN p_estado CHAR(1), 
    IN p_codperfil VARCHAR(2)
)
BEGIN
    -- Primero insertamos el usuario en la tabla 'usuarios'
    INSERT INTO usuarios (username, pass, estado, codigoempresa)
    VALUES (p_username, p_pass, p_estado, 1);  -- El código de empresa es 1 por defecto

    -- Después asignamos el perfil al usuario en la tabla 'segusuarioxperfil'
    INSERT INTO segusuarioxperfil (codperfil, nombreusuario)
    VALUES (p_codperfil, p_username);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `insertar_viaticos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `insertar_viaticos`(
IN xDescripcion VARCHAR(100),
IN xPasaje DECIMAL(18, 2),
IN xMenu DECIMAL(18, 2),
IN xIdEmpleado int,
IN xIdPeriodo int
)
BEGIN
INSERT INTO viaticos (Descripcion, Pasaje, Menu, IdEmpleado, IdPeriodo)
VALUES (xDescripcion, xPasaje, xMenu, xIdEmpleado, xIdPeriodo);

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ListaDepartamentosUbigeo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ListaDepartamentosUbigeo"()
BEGIN


select distinct  
substring(idubigeo, 1,2) as idDepartamento,  nomdep 
from ubigeo limit 1000;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ListaDistritoUbigeo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ListaDistritoUbigeo"(
in xdepartamento varchar(2), in xprovincia varchar(2)
)
BEGIN
select distinct substring(idubigeo, 5,2) as iddistrito, nomdist
from ubigeo
where substring(idubigeo, 1,2) = xdepartamento
and substring(idubigeo,3,2) = xprovincia
limit 1000;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ListaProvinciaUbigeo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ListaProvinciaUbigeo"(
in xdepartamento varchar(2)
)
BEGIN

select distinct substring(idubigeo, 3,2) as idprovincia, nomprov
from ubigeo 
where substring(idubigeo,1,2) = xdepartamento
limit 1000;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listarComunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listarComunicacion`()
BEGIN
SELECT * FROM comunicaciones;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_areas"()
BEGIN
    SELECT IdArea, descripcion FROM areas ORDER BY IdArea;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_articulos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_articulos"()
BEGIN
    SELECT 
        art.IdArticulo AS xCodigo,
        art.IdCategoria AS xIdCategoria,
        cat.descripcion AS xDescripcionCat,
        art.IdMarca AS xIdMarca,
        mar.descripcion AS xDescripcionMar,
        art.caracteristicas AS xCaracteristicas,
        art.descripcion AS xDescripcion,
        art.cantidad AS xCantidad
    FROM articulos art 
    LEFT JOIN categorias cat ON art.IdCategoria = cat.IdCategoria
    LEFT JOIN marcas mar ON art.IdMarca = mar.IdMarca;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_asistenciaimagendetalle` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_asistenciaimagendetalle"(in xfecha varchar(10), in xdni varchar(8), xhora varchar(8))
BEGIN
select dni, date_format(str_to_date(fecha, '%d/%m/%y'), '%d/%m/%Y')  as FechaFormato,   hora, nombre_equipo, imagen_en_bytes 
from gmadministracion.asistencia_imagenes  
where date_format(str_to_date(fecha, '%d/%m/%y'), '%d/%m/%Y') = xfecha
and dni  = xdni COLLATE utf8mb4_general_ci
and hora = xhora COLLATE utf8mb4_general_ci;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_asistenciaimagenes` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_asistenciaimagenes"(in xfecha varchar(10))
BEGIN
select dni, date_format(str_to_date(fecha, '%d/%m/%y'), '%d/%m/%Y')  as FechaFormato,   hora, nombre_equipo
/*, imagen_en_bytes */
from gmadministracion.asistencia_imagenes  
where date_format(str_to_date(fecha, '%d/%m/%y'), '%d/%m/%Y') = xfecha;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_bancos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_bancos"()
BEGIN
SELECT * FROM bancos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_cabeceracomprobante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_cabeceracomprobante`()
BEGIN
select C.NumeroComprobante as "Numero de Comprobante", 
DATE_FORMAT(C.FechaEmision, '%d/%m/%Y') as "Fecha de Emision",
DATE_FORMAT(C.FechaVencimiento, '%d/%m/%Y') as "Fecha de Vencimiento",
C.SubTotal as "Sub Total", C.Igv,
C.Total, P.Nombres as "Proveedores", T.Descripcion as "Tipo de Documento" from cabeceracomprobante C 
inner join proveedores P on C.IdProveedores= P.Id
inner join tiposdocumentos T on C.IdTipoDocumento= T.Id;

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_cajachica` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_cajachica`()
BEGIN
SELECT
	IdCajaChica AS Id,
    IdTransferenciaBancaria AS NroOperacion,
    Fecha,
    Descripcion,
    Entrada,
    Salida,
    Saldo
FROM cajachica;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_cargos"()
BEGIN
    SELECT IdCargo, Descripcion FROM cargos ORDER BY IdCargo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_carreras` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_carreras`()
BEGIN
SELECT*FROM carreras;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_categorias"()
BEGIN
    SELECT IdCategoria, Descripcion FROM categorias ORDER BY IdCategoria;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_comunicacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_comunicacion`()
BEGIN
select * from listar_vista_comunicaciones limit 50;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_comunicacionesfiltrados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_comunicacionesfiltrados`(in parFiltro char(1),in parFechaInicio varchar(10), in parFechaFin varchar(10), 
in parEstadoCodigo int, 
in parFlujoCodigo int, in parOrigen varchar(100), in parDestino varchar(100)
 )
BEGIN


set @condicion = ' where ';
set @parametrosFiltros = '';
set @comillaSimple = '\'';
set @cadenaParFechas =  if(length(parFechaInicio)=10,concat(' fecha between ', 
															@comillaSimple , parFechaInicio , @comillaSimple,
															' and ' ,@comillaSimple, parFechaFin, @comillaSimple, ' ') , '');														
set @cadenaParEstado = if(length(parEstadoCodigo)> 0, concat(' and Estado = ',  parEstadoCodigo , ' '), '');
set @cadenaParFlujo = if(length(parFlujoCodigo)>0, concat(' and Flujo = ',parFlujoCodigo ,' '), '');
set @cadenaParOrigen = if(length(parOrigen)> 0, concat('  and origen=', @comillaSimple,parOrigen,@comillaSimple , ' '), '');
set @cadenaParDestino = if(length(parDestino)>0, concat(' and destino=',@comillaSimple,parDestino, @comillaSimple , ' '), '');
/*
  set @sqldinamico = concat('select * from listar_vista_comunicaciones ', @condicion,@cadenaParFechas, @cadenaParEstado, 
  @cadenaParFlujo, @cadenaParOrigen , @cadenaParDestino);
  
 
  prepare stmt from @sqldinamico;
 
  EXECUTE stmt;
 select stmt;
 */
 if parFiltro = 'S' then
 
 if length(parOrigen) > 0 then
    
	SELECT 
        `comunicaciones`.`Id` AS `Id`,
        `comunicaciones`.`IdPeriodo` AS `IdPeriodo`,
        `comunicaciones`.`NombreProyecto` AS `NombreProyecto`,
        `comunicaciones`.`Tipo` AS `Tipo`,
        (CASE `comunicaciones`.`Tipo`
            WHEN 0 THEN 'Carta'
            WHEN 1 THEN 'Correo'
            WHEN 2 THEN 'Llamada'
        END) AS `TipoDesc`,
        `comunicaciones`.`CodDoc` AS `CodDoc`,
        `comunicaciones`.`Origen` AS `Origen`,
        `comunicaciones`.`Destino` AS `Destino`,
        `comunicaciones`.`Flujo` AS `Flujo`,
        (CASE `comunicaciones`.`Flujo`
            WHEN 0 THEN 'Emision'
            ELSE 'Recepcion'
        END) AS `FlujoDesc`,
        `comunicaciones`.`Asunto` AS `Asunto`,
        DATE_FORMAT(`comunicaciones`.`Fecha`, '%d/%m/%Y') AS `Fecha`,
        `comunicaciones`.`CodDocRespuesta` AS `CodDocRespuesta`,
        `comunicaciones`.`Estado` AS `Estado`,
        (CASE `comunicaciones`.`Estado`
            WHEN 0 THEN 'Proceso'
            WHEN 1 THEN 'Resuelto'
            WHEN 2 THEN 'Archivado'
        END) AS `EstadoDesc`,
        `comunicaciones`.`Enlace` AS `Enlace`,
        (TO_DAYS(CAST(DATE_FORMAT(NOW(), '%Y-%m-%d') AS DATE)) - TO_DAYS(`comunicaciones`.`Fecha`)) AS `Dias`
    FROM
        `comunicaciones`     
        where fecha >=convert(parFechaInicio,date) and fecha<= convert(parFechaFin,date)        
        and estado = parEstadoCodigo and flujo = parFlujoCodigo
        and origen = parOrigen and destino = parDestino ;
	else
    SELECT 
        `comunicaciones`.`Id` AS `Id`,
        `comunicaciones`.`IdPeriodo` AS `IdPeriodo`,
        `comunicaciones`.`NombreProyecto` AS `NombreProyecto`,
        `comunicaciones`.`Tipo` AS `Tipo`,
        (CASE `comunicaciones`.`Tipo`
            WHEN 0 THEN 'Carta'
            WHEN 1 THEN 'Correo'
            WHEN 2 THEN 'Llamada'
        END) AS `TipoDesc`,
        `comunicaciones`.`CodDoc` AS `CodDoc`,
        `comunicaciones`.`Origen` AS `Origen`,
        `comunicaciones`.`Destino` AS `Destino`,
        `comunicaciones`.`Flujo` AS `Flujo`,
        (CASE `comunicaciones`.`Flujo`
            WHEN 0 THEN 'Emision'
            ELSE 'Recepcion'
        END) AS `FlujoDesc`,
        `comunicaciones`.`Asunto` AS `Asunto`,
        DATE_FORMAT(`comunicaciones`.`Fecha`, '%d/%m/%Y') AS `Fecha`,
        `comunicaciones`.`CodDocRespuesta` AS `CodDocRespuesta`,
        `comunicaciones`.`Estado` AS `Estado`,
        (CASE `comunicaciones`.`Estado`
            WHEN 0 THEN 'Proceso'
            WHEN 1 THEN 'Resuelto'
            WHEN 2 THEN 'Archivado'
        END) AS `EstadoDesc`,
        `comunicaciones`.`Enlace` AS `Enlace`,
        (TO_DAYS(CAST(DATE_FORMAT(NOW(), '%Y-%m-%d') AS DATE)) - TO_DAYS(`comunicaciones`.`Fecha`)) AS `Dias`
    FROM
        `comunicaciones`     
        where fecha >= convert(parFechaInicio,date) and fecha<=convert(parFechaFin,date) 
        and estado = parEstadoCodigo and flujo = parFlujoCodigo;
        
    End if;
    
 Else
 
 
   SELECT 
        `comunicaciones`.`Id` AS `Id`,
        `comunicaciones`.`IdPeriodo` AS `IdPeriodo`,
        `comunicaciones`.`NombreProyecto` AS `NombreProyecto`,
        `comunicaciones`.`Tipo` AS `Tipo`,
        (CASE `comunicaciones`.`Tipo`
            WHEN 0 THEN 'Carta'
            WHEN 1 THEN 'Correo'
            WHEN 2 THEN 'Llamada'
        END) AS `TipoDesc`,
        `comunicaciones`.`CodDoc` AS `CodDoc`,
        `comunicaciones`.`Origen` AS `Origen`,
        `comunicaciones`.`Destino` AS `Destino`,
        `comunicaciones`.`Flujo` AS `Flujo`,
        (CASE `comunicaciones`.`Flujo`
            WHEN 0 THEN 'Emision'
            ELSE 'Recepcion'
        END) AS `FlujoDesc`,
        `comunicaciones`.`Asunto` AS `Asunto`,
        DATE_FORMAT(`comunicaciones`.`Fecha`, '%d/%m/%Y') AS `Fecha`,
        `comunicaciones`.`CodDocRespuesta` AS `CodDocRespuesta`,
        `comunicaciones`.`Estado` AS `Estado`,
        (CASE `comunicaciones`.`Estado`
            WHEN 0 THEN 'Proceso'
            WHEN 1 THEN 'Resuelto'
            WHEN 2 THEN 'Archivado'
        END) AS `EstadoDesc`,
        `comunicaciones`.`Enlace` AS `Enlace`,
        (TO_DAYS(CAST(DATE_FORMAT(NOW(), '%Y-%m-%d') AS DATE)) - TO_DAYS(`comunicaciones`.`Fecha`)) AS `Dias`
    FROM
        `comunicaciones`   ;
        End if;

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_contactos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_contactos`()
BEGIN
select * from contactos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_contratosdeproyectos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_contratosdeproyectos`()
BEGIN
Select IdContratoProyecto, cdp.IdProyecto, p.Nombre as NombreProyecto, 
		NroDocumentoProyecto, cdp.IdContratante1, cte.NombreEmpresa,
    FechaInicio, FechaFin, ImporteTotal,  Estado,
    (case when Estado = 'A' then 'Activo' else 'Inactivo' end) as DescripcionEstado, Observacion 
	From contratosdeproyectos  cdp left join Proyectos p on  cdp.idproyecto = p.idproyecto 
    left join contratantes cte on cdp.IdContratante1 =  cte.IdContratante;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_contratosdeproyectos_v2` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_contratosdeproyectos_v2"()
BEGIN
    SELECT
        c.IdContratoProyecto,
        c.IdProyecto,
        p.Nombre AS NombreProyecto,
        c.IdContratante1 AS IdContratante,
        ct.NroDocumento AS RUC,
        ct.NombreEmpresa,
        c.NroDocumentoProyecto,
        c.TipoContrato,
        c.IdContratoPadre,
        padre.NroDocumentoProyecto AS NroContratoPadre,
        c.FechaInicio,
        c.FechaFin,
        c.ImporteTotal,
        c.Moneda,
        c.Estado,
        CASE
            WHEN c.Estado = 'A' THEN 'Activo'
            ELSE 'Inactivo'
        END AS DescripcionEstado,
        c.Observacion,
        c.FechaRegistro,
        c.FechaActualizacion
    FROM contratosdeproyectos c
    JOIN proyectos p
      ON p.IdProyecto = c.IdProyecto
    JOIN contratantes ct
      ON ct.IdContratante = c.IdContratante1
    LEFT JOIN contratosdeproyectos padre
      ON padre.IdContratoProyecto = c.IdContratoPadre
    ORDER BY
        COALESCE(c.IdContratoPadre, c.IdContratoProyecto),
        CASE c.TipoContrato
            WHEN 'PRINCIPAL' THEN 0
            WHEN 'ADENDA' THEN 1
            WHEN 'MODIFICATORIA' THEN 2
            ELSE 3
        END,
        c.IdContratoProyecto;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_credencial` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_credencial`()
BEGIN
	select * from credenciales;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_ctransferencias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_ctransferencias"()
BEGIN
    SELECT IdCuentaBancaria, Nombres FROM cuentasbancarias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_cuentas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_cuentas"()
BEGIN
SELECT 
	c.IdCuentaBancaria, 
    c.TipoPropietario, 
    c.Nombres, 
    b.Descripcion AS 'Banco', 
	c.NroCuenta AS 'CCC', 
    c.NroCuentaInterbancaria AS 'CCI', 
    c.TipoMoneda
FROM cuentasbancarias c 
INNER JOIN bancos b 
ON c.IdBanco = b.IdBanco
ORDER BY c.IdCuentaBancaria;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_cuentas_transferencias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_cuentas_transferencias`()
BEGIN
SELECT Nombres FROM cuentasbancarias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_datosacademicos_carreras` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_datosacademicos_carreras`()
BEGIN
SELECT Descripcion FROM carreras;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_datosacademicos_facultades` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_datosacademicos_facultades`()
BEGIN
SELECT Descripcion FROM facultades;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_datosacademicos_instituciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_datosacademicos_instituciones`()
BEGIN
SELECT RazonSocial FROM institucioneseducativas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_departamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_departamentos"()
BEGIN
	SELECT * FROM departamentos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_emple` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_emple"(in estado char(1))
BEGIN
if estado = 'T' then
	
		SELECT 
			E.IdEmpleado AS Id, 
			E.Apellidos, 
			E.Nombres, 
			DATE_FORMAT(E.FechaNacimiento, '%d/%m/%Y') AS FechaNacimiento, 
			E.Correo, 
			E.Dni, 
			E.Celular, 
			E.Distrito, 
			E.Direccion, 
			A.IdArea ,
			A.Descripcion AS Area, 
			C.IdCargo,
			C.Descripcion AS Cargo, 
			T.Descripcion AS TipoEmpleado,
            E.IdTipoEmpleado
		FROM empleados E 
		INNER JOIN areas A ON E.IdArea = A.IdArea
		INNER JOIN cargos C ON E.IdCargo = C.IdCargo
		INNER JOIN tiposempleados T ON E.IdTipoEmpleado = T.IdTipoEmpleado
		
		ORDER BY E.IdEmpleado ASC;
	elseif estado = 'A' then
		SELECT 
				E.IdEmpleado AS Id, 
				E.Apellidos, 
				E.Nombres, 
				DATE_FORMAT(E.FechaNacimiento, '%d/%m/%Y') AS FechaNacimiento, 
				E.Correo, 
				E.Dni, 
				E.Celular, 
				E.Distrito, 
				E.Direccion, 
				A.IdArea ,
				A.Descripcion AS Area, 
				C.IdCargo,
				C.Descripcion AS Cargo, 
				T.Descripcion AS TipoEmpleado,
                E.IdTipoEmpleado
			FROM empleados E 
			INNER JOIN areas A ON E.IdArea = A.IdArea
			INNER JOIN cargos C ON E.IdCargo = C.IdCargo
			INNER JOIN tiposempleados T ON E.IdTipoEmpleado = T.IdTipoEmpleado
			WHERE E.estado = 'A'
			ORDER BY E.IdEmpleado ASC;
        elseif estado = 'I' then
			SELECT 
				E.IdEmpleado AS Id, 
				E.Apellidos, 
				E.Nombres, 
				DATE_FORMAT(E.FechaNacimiento, '%d/%m/%Y') AS FechaNacimiento, 
				E.Correo, 
				E.Dni, 
				E.Celular, 
				E.Distrito, 
				E.Direccion, 
				A.IdArea ,
				A.Descripcion AS Area, 
				C.IdCargo,
				C.Descripcion AS Cargo, 
				T.Descripcion AS TipoEmpleado,
                E.IdTipoEmpleado
			FROM empleados E 
			INNER JOIN areas A ON E.IdArea = A.IdArea
			INNER JOIN cargos C ON E.IdCargo = C.IdCargo
			INNER JOIN tiposempleados T ON E.IdTipoEmpleado = T.IdTipoEmpleado
			WHERE E.estado = 'I'
			ORDER BY E.IdEmpleado ASC;
    end if;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_empleados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_empleados`()
BEGIN
SELECT * FROM empleados;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_empleados_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_empleados_areas`()
BEGIN
 SELECT *
 FROM areas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_empleados_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_empleados_cargos`()
BEGIN
SELECT * 
FROM cargos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_estadospv` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_estadospv"()
BEGIN
    SELECT codigo, descripcion, tipo
    FROM estadoentidades
    WHERE tipo = 'PV'
    ORDER BY codigo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_facultades` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_facultades`()
BEGIN
SELECT * FROM facultades;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_horario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_horario"()
BEGIN
    SELECT 
        h.idhorario,
        h.dni,
        CONCAT(e.nombres, ' ', e.apellidos) AS nombre_completo,
        e.celular,
        c.descripcion,
        h.lunes_he,
        h.lunes_hs,
        h.martes_he,
        h.martes_hs,
        h.miercoles_he,
        h.miercoles_hs,
        h.jueves_he,
        h.jueves_hs,
        h.viernes_he,
        h.viernes_hs,
        h.sabado_he,
        h.sabado_hs,
        h.domingo_he,
        h.domingo_hs
    FROM horario h
	LEFT JOIN empleados e ON h.dni = e.dni
    LEFT JOIN carreras c ON e.idcarrera = c.IdCarrera;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_id_TransBanca` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_id_TransBanca"()
BEGIN
SELECT IdTransferenciaBancaria FROM transferenciasbancarias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_instituciones` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_instituciones"()
BEGIN
    SELECT 
        i.IdInstitucionEducativa,
        i.Ruc,
        i.RazonSocial,
        i.Direccion,
        i.Sede,
        i.IdUbigeo,

        -- UBIGEO descompuesto
        SUBSTRING(u.idubigeo, 1, 2) AS iddepartamento,
        u.nomdep AS nomdepartamento,

        SUBSTRING(u.idubigeo, 3, 2) AS idprovincia,
        u.nomprov AS nomprovincia,

        SUBSTRING(u.idubigeo, 5, 2) AS iddistrito,
        u.nomdist AS nomdistrito

    FROM institucioneseducativas i
    LEFT JOIN ubigeo u ON i.IdUbigeo = u.idubigeo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_marcas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_marcas"()
BEGIN
    SELECT 
        IdMarca, 
        descripcion 
    FROM 
        marcas
    ORDER BY 
        descripcion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_menugenerales` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_menugenerales"()
BEGIN
    SELECT codigo, etiqueta, nivel1, nivel2, nivel3, codmodulo
    FROM segmenu
    WHERE codmodulo = '01'
    ORDER BY nivel1, nivel2, nivel3;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_menusxperfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_menusxperfil"(IN p_codperfil CHAR(2))
BEGIN
    SELECT m.codigo, m.etiqueta, m.nivel1, m.nivel2, m.nivel3, m.codmodulo
    FROM segmenu m
    INNER JOIN segmenuxperfil mp 
        ON m.codigo = mp.codmenu 
        AND m.codmodulo = mp.codmodulo
    WHERE mp.codperfil = p_codperfil
      AND m.codmodulo = '01'
    ORDER BY m.nivel1, m.nivel2, m.nivel3;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_Menuxperfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_Menuxperfil"(in xcodmodulo varchar(2), in xcodperfil varchar(2))
BEGIN
select  frm.nombre 
/*menu.etiqueta, menu.nivel1, menu.nivel2, menu.codigoFormulario, frm.nombre */
from segmenuxperfil mxp
inner join segperfil perfil
on mxp.codperfil = perfil.codperfil
and mxp.codmodulo = perfil.codmodulo
inner join segmenu menu 
on menu.codmodulo = mxp.codmodulo
and menu.codigo = mxp.codmenu
inner join segformulario frm
on frm.idformulario = menu.codigoFormulario
and frm.codmodulo = menu.codmodulo
where perfil.codmodulo = xcodmodulo
and perfil.codperfil = xcodperfil
order by menu.nivel1 asc, menu.nivel2 asc;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_modulo`()
BEGIN
SELECT * FROM modulos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_objetoestudio` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_objetoestudio`()
BEGIN
	select * from objetosestudio;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_objetoestudiosxproyecto` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_objetoestudiosxproyecto`(in xidproyecto int )
BEGIN
	Select idproyecto, idobjetoestudio, Estado
		from proyectoxobjetoestudio where idproyecto = xidproyecto;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_Perfiles` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_Perfiles"()
BEGIN
    SELECT codperfil, nomperfil
    FROM segperfil
    ORDER BY nomperfil;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_perfilxusuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_perfilxusuario"(in xcodmodulo varchar(2), in xusuario varchar(20) )
BEGIN
select uxp.codperfil , perfil.nomperfil
/*, usu.username , perfil.nomperfil*/
from segusuarioxperfil  uxp inner join usuarios usu 
on uxp.nombreusuario = usu.username
inner join segperfil perfil
on perfil.codperfil = uxp.codperfil

where uxp.nombreusuario = xusuario
and perfil.codmodulo = xcodmodulo;

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_periodos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_periodos`()
BEGIN
 SELECT  * FROM periodos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_proveedores` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_proveedores"()
BEGIN 
SELECT 
        p.IdProveedor,
        p.idUbigeo,           
        u.nomdep AS Departamento,
        u.nomprov AS Provincia,
        u.nomdist AS Distrito,
        p.Nombres,
        p.Direccion,
        p.Correo,
        p.Telefono,
        p.Celular,
        p.Ruc,
        ae.descripcion AS Rubro,   
        p.Estado
    FROM proveedores p
    LEFT JOIN ubigeo u 
        ON p.idUbigeo = u.idubigeo
    LEFT JOIN actividadeseconomicas ae
        ON p.idrubro = ae.codigo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_proveedores_departamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_proveedores_departamentos`()
BEGIN
	SELECT * FROM departamentos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_proveedores_reporte` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_proveedores_reporte"()
BEGIN

    SELECT 
        p.Nombres,
        p.Ruc,
        u.nomdep  AS Departamento,
        u.nomprov AS Provincia,
        u.nomdist AS Distrito,
        
        p.Direccion,
        p.Correo,
        p.Telefono,
        p.Celular,
        ae.descripcion AS Rubro,
        p.Estado
    FROM proveedores p
    LEFT JOIN ubigeo u 
        ON p.idUbigeo = u.idubigeo
    LEFT JOIN actividadeseconomicas ae
        ON p.idrubro = ae.codigo
        WHERE p.Nombres IS NOT NULL

    ORDER BY p.Nombres ASC, p.Ruc ASC;
    
   
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_proveedores_reporteConParametro` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_proveedores_reporteConParametro"(in xTipo char(1))
BEGIN
 SELECT 
        p.Nombres,
        p.Ruc,
        u.nomdep  AS Departamento,
        u.nomprov AS Provincia,
        u.nomdist AS Distrito,
        
        p.Direccion,
        p.Correo,
        p.Telefono,
        p.Celular,
        ae.descripcion AS Rubro,
        p.Estado
    FROM proveedores p
    LEFT JOIN ubigeo u 
        ON p.idUbigeo = u.idubigeo
    LEFT JOIN actividadeseconomicas ae
        ON p.idrubro = ae.codigo
        WHERE p.Nombres IS NOT NULL

    ORDER BY p.Nombres ASC, p.Ruc ASC;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_proyectoxcontratante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_proyectoxcontratante`()
BEGIN
select pytxctt.IdProyecto, ctt.NombreEmpresa , pyt.Nombre, pyt.Servicio
	from proyectoxcontratante pytxctt inner join contratantes ctt  
	on ctt.IdContratante = pytxctt.IdContratante
    inner join proyectos pyt on pyt.IdProyecto = pytxctt.IdProyecto ;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_recibos_honorarios` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_recibos_honorarios"()
BEGIN
    SELECT 
        IdReciboHonorario AS Id, 
        NroRecibo, 
        Ruc, 
        Nombres, 
        Apellidos,
        Distrito, 
        Direccion, 
        FormaPago, 
        Concepto, 
        ImporteNeto, 
        RetencionIr, 
        ImporteTotal, 
        FechaEmision
    FROM reciboshonorarios;   
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `Listar_reporte_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "Listar_reporte_empleado"(IN p_area VARCHAR(100))
BEGIN
    IF p_area = 'TODOS' OR p_area = '' OR p_area IS NULL THEN
        SELECT e.Apellidos, e.Nombres, e.Correo, e.Dni, e.Celular, a.descripcion AS Area
        FROM gmingenieros.empleados e
        INNER JOIN gmingenieros.areas a ON e.IdArea = a.IdArea;
    ELSE
        SELECT e.Apellidos, e.Nombres, e.Correo, e.Dni, e.Celular, a.descripcion AS Area
        FROM gmingenieros.empleados e
        INNER JOIN gmingenieros.areas a ON e.IdArea = a.IdArea
        WHERE a.descripcion = p_area;
    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_tipodocumento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_tipodocumento`()
BEGIN
SELECT 
	T.IdTipoDocumento, 
	T.Descripcion,  
	M.Descripcion AS Modulo, 
    M.IdModulo
FROM tiposdocumentos T 
INNER JOIN modulos M 
ON T.IdModulo = M.IdModulo;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_tipoempleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_tipoempleado"()
BEGIN
	SELECT IdTipoEmpleado, Descripcion FROM tiposempleados ORDER BY IdTipoEmpleado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_transferencias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_transferencias"()
BEGIN
    SELECT
        t.IdTransferenciaBancaria,
        t.IdPeriodo,
        t.NroOperacion,
        co.Nombres AS CuentaOrigen,
        cd.Nombres AS CuentaDestino,
        t.Fecha
    FROM transferenciasbancarias t
    LEFT JOIN cuentasbancarias co ON t.CuentaOrigen = co.IdCuentaBancaria
    LEFT JOIN cuentasbancarias cd ON t.CuentaDestino = cd.IdCuentaBancaria
    ORDER BY t.IdTransferenciaBancaria;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_usuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "listar_usuario"()
BEGIN
    SELECT 
        u.IdUsuario, 
        u.username, 
        u.pass, 
        (CASE WHEN u.estado = 'A' THEN 'Activo' ELSE 'Inactivo' END) AS estadousuario,
        perfil.nomperfil  -- Solo el nombre del perfil
    FROM usuarios u
    INNER JOIN segusuarioxperfil suxp ON u.username = suxp.nombreusuario
    INNER JOIN segperfil perfil ON suxp.codperfil = perfil.codperfil
    ORDER BY u.IdUsuario;  -- Ordenar por IdUsuario
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_viaticos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_viaticos`()
BEGIN
SELECT 
	v.IdViatico as Id, 
    v.Descripcion, 
    v.Pasaje, 
    v.Menu, 
    CONCAT(e.Nombres, " ", e.Apellidos) AS Empleado, 
    v.IdPeriodo AS Periodo
FROM viaticos v 
INNER JOIN empleados e 
ON v.IdEmpleado = e.IdEmpleado
ORDER BY IdViatico ASC;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_viaticos_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_viaticos_empleado`()
BEGIN
SELECT 
	IdEmpleado,
    CONCAT(Nombres, " ", Apellidos) AS Nombre_Completo
FROM empleados;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `listar_viaticos_periodo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `listar_viaticos_periodo`()
BEGIN
SELECT 
	IdPeriodo,
    Mes
FROM periodos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `Lista_empleados_sin_horarios` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "Lista_empleados_sin_horarios"()
BEGIN
    SELECT e.dni 
    FROM empleados e
    LEFT JOIN horario h ON e.dni = h.dni
    WHERE h.idhorario IS NULL;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `new_procedure` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `new_procedure`(in xIdCredencial int, in xCorreo varchar(200),
    in xClave varchar(200),
    in xAlias varchar(100),
    in xDescripcion varchar(200))
BEGIN
	update credencial 
    set Correo = xCorreo, Clave = xClave, Alias = xAlias, Descripcion = xDescripcion
    where IdCredecnail = xIdCredencial;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `nota_credito_insertar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "nota_credito_insertar"(
    IN p_IdComprobanteReferencia INT,
    IN p_Serie VARCHAR(10),
    IN p_Correlativo VARCHAR(20),
    IN p_FechaEmision DATE,
    IN p_HoraEmision TIME,
    IN p_ValorVenta DECIMAL(18,2),
    IN p_TasaIGV DECIMAL(5,2),
    IN p_TipoAfectacion VARCHAR(30),
    IN p_AfectaSaldo TINYINT,
    IN p_Motivo VARCHAR(1000),
    IN p_Observacion VARCHAR(1000),
    IN p_HipervinculoComprobante VARCHAR(1000)
)
BEGIN
    DECLARE v_tipo_nc INT;
    DECLARE v_tipo_ref CHAR(2);
    DECLARE v_IdEmpresaEmisora INT;
    DECLARE v_IdContratante INT;
    DECLARE v_IdDireccion INT;
    DECLARE v_IdProyecto INT;
    DECLARE v_IdContratoProyecto INT;
    DECLARE v_Moneda CHAR(3);
    DECLARE v_TipoCambio DECIMAL(10,4);
    DECLARE v_IdNC INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SET v_tipo_ref=NULL;

    SELECT
        tc.CodigoSunat,
        cp.IdEmpresaEmisora,
        cp.IdContratante,
        cp.IdDireccion,
        cp.IdProyecto,
        cp.IdContratoProyecto,
        cp.Moneda,
        cp.TipoCambio
    INTO
        v_tipo_ref,
        v_IdEmpresaEmisora,
        v_IdContratante,
        v_IdDireccion,
        v_IdProyecto,
        v_IdContratoProyecto,
        v_Moneda,
        v_TipoCambio
    FROM comprobantespago cp
    JOIN tiposcomprobante tc
      ON tc.IdTipoComprobante=cp.IdTipoComprobante
    WHERE cp.IdComprobante=p_IdComprobanteReferencia
    LIMIT 1;

    IF v_tipo_ref IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='La factura de referencia no existe.';
    END IF;

    IF v_tipo_ref<>'01' THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='La nota de credito debe referenciar una FACTURA tipo 01.';
    END IF;

    IF UPPER(TRIM(p_TipoAfectacion))
       NOT IN ('ANULACION','DESCUENTO','AJUSTE','MODIFICACION') THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='TipoAfectacion invalido.';
    END IF;

    IF p_AfectaSaldo NOT IN (0,1) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='AfectaSaldo debe ser 0 o 1.';
    END IF;

    IF p_ValorVenta IS NULL OR p_ValorVenta<0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='ValorVenta de NC invalido.';
    END IF;

    SELECT IdTipoComprobante INTO v_tipo_nc
    FROM tiposcomprobante
    WHERE CodigoSunat='07'
    LIMIT 1;

    IF v_tipo_nc IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='No existe tipo de comprobante SUNAT 07.';
    END IF;

    START TRANSACTION;

    INSERT INTO comprobantespago
    (
        IdEmpresaEmisora,
        IdContratante,
        IdDireccion,
        IdProyecto,
        IdTipoComprobante,
        IdContratoProyecto,
        Serie,
        Correlativo,
        FechaEmision,
        HoraEmision,
        ValorVenta,
        TasaIGV,
        Moneda,
        TipoCambio,
        CondicionPago,
        Observacion,
        HipervinculoComprobante
    )
    VALUES
    (
        v_IdEmpresaEmisora,
        v_IdContratante,
        v_IdDireccion,
        v_IdProyecto,
        v_tipo_nc,
        v_IdContratoProyecto,
        UPPER(TRIM(p_Serie)),
        TRIM(p_Correlativo),
        p_FechaEmision,
        p_HoraEmision,
        p_ValorVenta,
        COALESCE(p_TasaIGV,18.00),
        v_Moneda,
        v_TipoCambio,
        NULL,
        NULLIF(TRIM(p_Observacion),''),
        NULLIF(TRIM(p_HipervinculoComprobante),'')
    );

    SET v_IdNC=LAST_INSERT_ID();

    INSERT INTO notascredito
    (
        IdComprobanteNC,
        IdComprobanteReferencia,
        TipoAfectacion,
        AfectaSaldo,
        Motivo
    )
    VALUES
    (
        v_IdNC,
        p_IdComprobanteReferencia,
        UPPER(TRIM(p_TipoAfectacion)),
        p_AfectaSaldo,
        NULLIF(TRIM(p_Motivo),'')
    );

    COMMIT;

    SELECT
        v_IdNC AS IdComprobanteNCCreado,
        p_IdComprobanteReferencia AS IdFacturaReferencia;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ObtenerDescripcionesDepartamentos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ObtenerDescripcionesDepartamentos"()
BEGIN
    SELECT Descripcion
    FROM departamentos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ObtenerEmpleadoPorDni` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ObtenerEmpleadoPorDni"(IN dniBuscado VARCHAR(20))
BEGIN
    SELECT Dni
    FROM empleados
    WHERE dni = dniBuscado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `ObtenerEmpleadosOrdenados` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "ObtenerEmpleadosOrdenados"()
BEGIN
    SELECT dni AS NombreCompleto
    FROM empleados
    ORDER BY Nombres ASC;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_areas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_areas`()
BEGIN
select descripcion from areas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_cantidadobjetoestudioxproyecto` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_cantidadobjetoestudioxproyecto`(in xidproyecto int, out cantidad int)
BEGIN
	set cantidad  =  (select count(*)  from proyectoxobjetoestudio where idproyecto = xidproyecto);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_cantidad_asistencias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_cantidad_asistencias`(
IN xDni CHAR(8),
IN xPeriodo int,
OUT xCantidad INT
)
BEGIN
	DECLARE mes INT;
    DECLARE anio INT;
    
    SET mes = substring(xPeriodo, 1, 2);
    SET anio = substring(xPeriodo, 3);
    
    SELECT COUNT(*) INTO xCantidad FROM detalles_asistencia de
	INNER JOIN empleados e ON de.Idempleado = e.Idempleado
	WHERE year(de.Fecha) = anio AND month(de.Fecha) = mes
	AND e.Dni = xDni;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_cargos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_cargos`()
BEGIN
select Descripcion from cargos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_carrera` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_carrera`(
    IN p_idCarrera INT
)
BEGIN
    SELECT codigoCarrera, descripcion 
    FROM carreras 
    WHERE IdCarrera = p_idCarrera;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_categorias` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_categorias`()
BEGIN
SELECT 
    Descripcion
FROM categorias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_codigoperfil` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_codigoperfil"(IN p_nomperfil VARCHAR(100))
BEGIN
    SELECT codperfil FROM segperfil WHERE nomperfil = p_nomperfil;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_credencial` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_credencial`(
IN xid INT
)
BEGIN
SELECT 
	codigoCredencial, 
    Correo,
    Clave,
    Alias,
    Descripcion
    FROM credenciales
    WHERE IdCredencial = xid;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_datos_academicos` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_datos_academicos"(
xDni CHAR(8)
)
BEGIN
SELECT 
	e.nombres, e.apellidos, e.dni,
	i.RazonSocial AS Institucion, 
    f.Descripcion AS Facultad, 
    c.Descripcion AS Carrera, 
    e.Ciclo AS Ciclo, 
    e.CodigoEstudiante AS Codigo
FROM empleados e 
INNER JOIN institucioneseducativas i
ON e.IdInstitucionEducativa = i.IdInstitucionEducativa
INNER JOIN facultades f  
ON e.IdFacultad = f.IdFacultad
INNER JOIN carreras c 
ON e.IdCarrera = c.IdCarrera
WHERE e.dni = xDni;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_departamento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_departamento"(
IN p_idDepartamento INT
)
BEGIN
	SELECT * FROM departamentos
    WHERE IdDepartamento = p_idDepartamento;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_detalle_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_detalle_asistencia`(
IN xDni CHAR(8),
IN xFecha CHAR(10),
OUT xId INT
)
BEGIN
	SELECT de.Id INTO xId FROM detalles_asistencia AS de
    INNER JOIN empleados AS e ON de.Id_empleado = e.ID
    WHERE e.Dni = xDni AND de.Fecha = STR_TO_DATE(xFecha, '%d/%m/%Y');
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_facultad` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_facultad`(
    IN p_idInstitucion INT
)
BEGIN
    SELECT codigoFacultad, Descripcion
    FROM facultades
    WHERE IdFacultad = p_idInstitucion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_horario_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_horario_empleado`(
IN xDni CHAR(8),
IN xFecha CHAR(10)
)
BEGIN
SELECT de.Hora_entrada, de.Hora_salida, de.Duracion, de.Observaciones
FROM detalles_asistencia de INNER JOIN empleados e ON de.idempleado = e.Idempleado;
/*WHERE de.Fecha = STR_TO_DATE(xFecha, '%d/%m/%Y') AND e.DNI = xDni;*/
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `Obtener_IdDepartamentoPorDescripcion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "Obtener_IdDepartamentoPorDescripcion"(IN descripcionBuscada VARCHAR(100))
BEGIN
    SELECT IdDepartamento
    FROM departamentos
    WHERE Descripcion = descripcionBuscada;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_area` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_area`(
IN pDescripcion VARCHAR(100)
)
BEGIN
SELECT IdArea
    FROM areas
    WHERE descripcion = pDescripcion
    LIMIT 1; 
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_asistencia`(
    IN xDni CHAR(8),
    IN xFecha CHAR(10),
    IN xHora CHAR(8),
    OUT xId INT
)
BEGIN
	SELECT Id INTO xId
    FROM asistencias
    WHERE Dni = xDni AND Fecha = STR_TO_DATE(xFecha, '%d/%m/%Y') AND Hora = xHora;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_cargo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_cargo`(
IN pDescripcion VARCHAR(100)
)
BEGIN
 SELECT IdCargo
    FROM cargos
    WHERE Descripcion = pDescripcion
    LIMIT 1; 
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_categoria` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_categoria`(
    IN pDescripcion VARCHAR(100)
)
BEGIN
   SELECT IdCategoria
    FROM categorias
    WHERE Descripcion = pDescripcion
    LIMIT 1; 
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_departamento` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_id_departamento"(
    IN p_descripcion VARCHAR(100)
)
BEGIN
    SELECT IdDepartamento
    FROM departamentos
    WHERE Descripcion = p_descripcion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_detalle_asistencia` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_detalle_asistencia`(
IN xDni CHAR(8),
IN xFecha CHAR(10),
IN xHoraEntrada CHAR(8),
OUT xId INT
)
BEGIN
	SELECT de.Id INTO xId FROM detalles_asistencia de
	INNER JOIN empleados e ON de.Idempleado = e.Idempleado
	WHERE e.Dni = xDni AND de.Fecha = str_to_date(xFecha, '%d/%m/%Y')
    AND de.Hora_entrada = xHoraEntrada;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_empleado` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_id_empleado"(
IN nombre_completo VARCHAR(50)
)
BEGIN
    SELECT IdEmpleado 
    FROM empleados 
    WHERE LOWER(CONCAT(Nombres, ' ', Apellidos)) = LOWER(nombre_completo);
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_marca` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_marca`(
    IN pDescripcion VARCHAR(100)
)
BEGIN
    SELECT IdMarca
    FROM marcas
    WHERE descripcion = pDescripcion
    LIMIT 1;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_modulo`(
IN pDescripcion VARCHAR(100)
)
BEGIN
SELECT *
FROM modulos
WHERE descripcion = pDescripcion
LIMIT 1;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_Operacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_Operacion`(
IN pDescripcion VARCHAR(20)
)
BEGIN
SELECT IdTransferenciaBancaria
    FROM transferenciasbancarias
    WHERE NroOperacion = pDescripcion
    LIMIT 1; 
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_periodo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_id_periodo`(
IN pMes int
)
BEGIN
SELECT IdPeriodo
FROM periodos
WHERE Mes = pMes
LIMIT 1; 
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_id_TransBanca` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_id_TransBanca"(
    IN pId INT
)
BEGIN
    SELECT * FROM transferenciasbancarias
    WHERE IdTransferenciaBancaria = pId;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_institucion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_institucion`(
    IN p_idInstitucion INT
)
BEGIN
    SELECT codigoInstituciones, Ruc, RazonSocial, Direccion, Sede 
    FROM institucioneseducativas 
    WHERE IdInstitucionEducativa = p_idInstitucion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_institucion_id` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_institucion_id`(
IN idInstitucion INT
)
BEGIN
    SELECT codigoInstituciones, Ruc, RazonSocial, Direccion, Sede 
    FROM institucioneseducativas 
    WHERE IdInstitucionEducativa = idInstitucion;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_marcas` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_marcas`()
BEGIN
SELECT 
    descripcion
FROM marcas;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_modulo` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_modulo`()
BEGIN
SELECT * FROM modulos;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_operacion` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_operacion`()
BEGIN
SELECT NroOperacion FROM transferenciasbancarias;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_proveedor` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "obtener_proveedor"(
    IN p_id INT
)
BEGIN
SELECT 
    p.IdProveedor,
    p.idUbigeo,
    u.nomdep AS Departamento,
    u.nomprov AS Provincia,
    u.nomdist AS Distrito,
    p.Nombres,
    p.Direccion,
    p.Correo,
    p.Telefono,
    p.Celular,
    p.Ruc,
    p.idrubro AS Rubro,  
    p.Estado
FROM proveedores p
LEFT JOIN ubigeo u 
    ON p.idUbigeo = u.idubigeo
WHERE p.IdProveedor = p_id;

END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_proyectosxcontratante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_proyectosxcontratante`(in idcontratante int )
BEGIN
select pytxctt.IdProyecto, ctt.NombreEmpresa , pyt.Nombre, pyt.Servicio
	from proyectoxcontratante pytxctt inner join contratantes ctt  
	on ctt.IdContratante = pytxctt.IdContratante
    inner join proyectos pyt on pyt.IdProyecto = pytxctt.IdProyecto 
    where pytxctt.IdContratante  = idcontratante;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `obtener_siguiente_id_cajachica` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'ONLY_FULL_GROUP_BY,STRICT_TRANS_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER=`root`@`%` PROCEDURE `obtener_siguiente_id_cajachica`()
BEGIN
 SELECT IFNULL(MAX(IdCajaChica) + 1, 1) AS SiguienteId FROM cajachica;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `pago_aplicar` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "pago_aplicar"(
    IN p_IdDepositoBancario INT,
    IN p_IdComprobante INT,
    IN p_MontoAplicado DECIMAL(18,2),
    IN p_MontoConsumidoDeposito DECIMAL(18,2),
    IN p_TipoCambioAplicado DECIMAL(10,4)
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE v_codigo CHAR(2);
    DECLARE v_saldo DECIMAL(18,2);
    DECLARE v_id INT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    IF p_MontoAplicado IS NULL OR p_MontoAplicado <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='MontoAplicado debe ser mayor que cero.';
    END IF;

    SELECT COUNT(*) INTO v_existe
    FROM depositosbanco
    WHERE IdDepositoBancario = p_IdDepositoBancario;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El deposito indicado no existe.';
    END IF;

    SET v_codigo = NULL;

    SELECT tc.CodigoSunat
      INTO v_codigo
    FROM comprobantespago cp
    JOIN tiposcomprobante tc
      ON tc.IdTipoComprobante = cp.IdTipoComprobante
    WHERE cp.IdComprobante = p_IdComprobante
    LIMIT 1;

    IF v_codigo IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='El comprobante indicado no existe.';
    END IF;

    IF v_codigo <> '01' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='Solo se pueden aplicar pagos a FACTURAS tipo 01.';
    END IF;

    SET v_saldo = NULL;

    SELECT ve.Saldo
      INTO v_saldo
    FROM comprobantespago cp
    JOIN vistaestadofacturacion ve
      ON ve.Serie = cp.Serie
     AND ve.Correlativo = cp.Correlativo
     AND ve.FechaEmision = cp.FechaEmision
     AND ve.Tipo = 'FACTURA'
    WHERE cp.IdComprobante = p_IdComprobante
    LIMIT 1;

    IF v_saldo IS NOT NULL
       AND p_MontoAplicado > v_saldo + 0.01 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='MontoAplicado supera el saldo actual de la factura.';
    END IF;

    START TRANSACTION;

    INSERT INTO pagosfactura
    (
        IdDepositoBancario,
        IdComprobante,
        MontoAplicado,
        MontoConsumidoDeposito,
        TipoCambioAplicado
    )
    VALUES
    (
        p_IdDepositoBancario,
        p_IdComprobante,
        p_MontoAplicado,
        p_MontoConsumidoDeposito,
        p_TipoCambioAplicado
    );

    SET v_id = LAST_INSERT_ID();

    COMMIT;

    SELECT v_id AS IdPagoFacturaCreado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `pago_revertir` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "pago_revertir"(
    IN p_IdPagoFactura INT
)
BEGIN
    DECLARE v_existe INT DEFAULT 0;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

    SELECT COUNT(*) INTO v_existe
    FROM pagosfactura
    WHERE IdPagoFactura = p_IdPagoFactura;

    IF v_existe <> 1 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT='La aplicacion de pago indicada no existe.';
    END IF;

    START TRANSACTION;

    DELETE FROM pagosfactura
    WHERE IdPagoFactura = p_IdPagoFactura;

    COMMIT;

    SELECT 'APLICACION_REVERTIDA' AS Resultado;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `sp_vta_consultar_comprobante` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "sp_vta_consultar_comprobante"(
    IN p_busqueda VARCHAR(50)
)
BEGIN
    DECLARE v_busqueda VARCHAR(50);
    DECLARE v_comprobante VARCHAR(50);

    SET v_busqueda = TRIM(p_busqueda);

    IF v_busqueda IS NULL OR v_busqueda = '' THEN

        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT =
        'Debe indicar IdComprobante o Serie-Correlativo.';

    ELSEIF v_busqueda REGEXP '^[0-9]+$' THEN

        SET v_comprobante = NULL;

        SELECT CONCAT(Serie, '-', Correlativo)
          INTO v_comprobante
        FROM comprobantespago
        WHERE IdComprobante = CAST(v_busqueda AS UNSIGNED)
        LIMIT 1;

        IF v_comprobante IS NULL THEN
            SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT =
            'No existe un comprobante con ese IdComprobante.';
        END IF;

        SELECT *
        FROM vista_comprobante_excel
        WHERE UPPER(Comprobante) = UPPER(v_comprobante);

    ELSE

        SELECT *
        FROM vista_comprobante_excel
        WHERE UPPER(Comprobante) = UPPER(v_busqueda);

    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;
/*!50003 DROP PROCEDURE IF EXISTS `validar_usuario` */;
/*!50003 SET @saved_cs_client      = @@character_set_client */ ;
/*!50003 SET @saved_cs_results     = @@character_set_results */ ;
/*!50003 SET @saved_col_connection = @@collation_connection */ ;
/*!50003 SET character_set_client  = utf8mb4 */ ;
/*!50003 SET character_set_results = utf8mb4 */ ;
/*!50003 SET collation_connection  = utf8mb4_0900_ai_ci */ ;
/*!50003 SET @saved_sql_mode       = @@sql_mode */ ;
/*!50003 SET sql_mode              = 'REAL_AS_FLOAT,PIPES_AS_CONCAT,ANSI_QUOTES,IGNORE_SPACE,ONLY_FULL_GROUP_BY,ANSI,STRICT_ALL_TABLES,NO_ZERO_IN_DATE,NO_ZERO_DATE,ERROR_FOR_DIVISION_BY_ZERO,NO_ENGINE_SUBSTITUTION' */ ;
DELIMITER ;;
CREATE DEFINER="root"@"%" PROCEDURE "validar_usuario"(
    IN p_username VARCHAR(100),
    IN p_pass VARCHAR(100)
)
BEGIN
    DECLARE v_estado CHAR(1);
    DECLARE v_count INT;

    -- Verifica si el usuario existe con ese username y contraseña
    SELECT COUNT(*)
    INTO v_count
    FROM usuarios
    WHERE username = p_username AND pass = p_pass;

    IF v_count = 0 THEN
        SELECT 'USUARIO NO ENCONTRADO' AS resultado;
    ELSE
        SELECT estado INTO v_estado
        FROM usuarios
        WHERE username = p_username AND pass = p_pass;

        IF v_estado = 'A' THEN
            SELECT 'ACCESO PERMITIDO' AS resultado;
        ELSE
            SELECT 'ACCESO DENEGADO' AS resultado;
        END IF;
    END IF;
END ;;
DELIMITER ;
/*!50003 SET sql_mode              = @saved_sql_mode */ ;
/*!50003 SET character_set_client  = @saved_cs_client */ ;
/*!50003 SET character_set_results = @saved_cs_results */ ;
/*!50003 SET collation_connection  = @saved_col_connection */ ;

--
-- Final view structure for view `listar_vista_comunicaciones`
--

/*!50001 DROP VIEW IF EXISTS `listar_vista_comunicaciones`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`%` SQL SECURITY DEFINER */
/*!50001 VIEW `listar_vista_comunicaciones` AS select `comunicaciones`.`IdComunicacion` AS `Id`,`comunicaciones`.`IdPeriodo` AS `IdPeriodo`,`comunicaciones`.`NombreProyecto` AS `NombreProyecto`,`comunicaciones`.`Tipo` AS `Tipo`,(case `comunicaciones`.`Tipo` when 0 then 'Carta' when 1 then 'Correo' when 2 then 'Llamada' end) AS `TipoDesc`,`comunicaciones`.`CodDoc` AS `CodDoc`,`comunicaciones`.`Origen` AS `Origen`,`comunicaciones`.`Destino` AS `Destino`,`comunicaciones`.`Flujo` AS `Flujo`,(case `comunicaciones`.`Flujo` when 0 then 'Emision' else 'Recepcion' end) AS `FlujoDesc`,`comunicaciones`.`Asunto` AS `Asunto`,date_format(`comunicaciones`.`Fecha`,'%d/%m/%Y') AS `Fecha`,`comunicaciones`.`CodDocRespuesta` AS `CodDocRespuesta`,`comunicaciones`.`estado` AS `Estado`,(case `comunicaciones`.`estado` when 0 then 'Proceso' when 1 then 'Resuelto' when 2 then 'Archivado' end) AS `EstadoDesc`,`comunicaciones`.`Enlace` AS `Enlace`,(to_days(cast(date_format(now(),'%Y-%m-%d') as date)) - to_days(`comunicaciones`.`Fecha`)) AS `Dias` from `comunicaciones` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `verPersonalSinDatos`
--

/*!50001 DROP VIEW IF EXISTS `verPersonalSinDatos`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`%` SQL SECURITY DEFINER */
/*!50001 VIEW `verPersonalSinDatos` AS select `empleados`.`Celular` AS `celular`,`empleados`.`Dni` AS `dni`,`empleados`.`Correo` AS `correo`,`empleados`.`Apellidos` AS `apellidos`,`empleados`.`Nombres` AS `nombres`,`empleados`.`IdArea` AS `idarea`,`empleados`.`IdCargo` AS `idcargo`,`empleados`.`IdEmpleado` AS `IdEmpleado` from `empleados` where ((`empleados`.`Celular` is null) and (`empleados`.`Dni` is null) and (`empleados`.`Correo` is null)) limit 500 */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `verproductosxalmacen`
--

/*!50001 DROP VIEW IF EXISTS `verproductosxalmacen`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`%` SQL SECURITY DEFINER */
/*!50001 VIEW `verproductosxalmacen` AS select `art`.`IdArticulo` AS `IdArticulo`,`art`.`descripcion` AS `nombrearticulo`,`almxart`.`anio` AS `anio`,`almxart`.`mes` AS `mes`,`almxart`.`cantidad` AS `cantidad`,`alm`.`idalmacen` AS `idalmacen`,`alm`.`descripcion` AS `nombrealmacen`,`almxart`.`movimiento` AS `movimiento` from ((`almacenxarticulo` `almxart` join `articulos` `art` on((`almxart`.`idarticulo` = `art`.`IdArticulo`))) join `almacenes` `alm` on((`almxart`.`idalmacen` = `alm`.`idalmacen`))) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vista_comprobante_excel`
--

/*!50001 DROP VIEW IF EXISTS `vista_comprobante_excel`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`%` SQL SECURITY DEFINER */
/*!50001 VIEW `vista_comprobante_excel` AS select (case when (`tc`.`CodigoSunat` = '01') then 'FACTURA' when (`tc`.`CodigoSunat` = '07') then 'NC' else `tc`.`Descripcion` end) AS `TipoComprobante`,concat(`cp`.`Serie`,'-',`cp`.`Correlativo`) AS `Comprobante`,`cp`.`FechaEmision` AS `FechaEmision`,`c`.`NroDocumento` AS `RUC`,`c`.`NombreEmpresa` AS `Contratante`,`cd`.`Direccion` AS `Direccion`,`p`.`Nombre` AS `Proyecto`,(case when (`tc`.`CodigoSunat` = '07') then `nc`.`Motivo` else `cc`.`Descripcion` end) AS `Descripcion`,`cp`.`ValorVenta` AS `ValorVenta`,`cp`.`IGV` AS `IGV`,`cp`.`Total` AS `Total`,`cp`.`Moneda` AS `Moneda`,`ve`.`MontoDetraccion` AS `MontoDetraccion`,`ve`.`DepositoAEfectuar` AS `DepositoAEfectuar`,`ve`.`DepositoBanco` AS `DepositoBanco`,`ve`.`FechaAbono` AS `FechaAbono`,`ve`.`Banco` AS `Banco`,`ve`.`Saldo` AS `Saldo`,`ve`.`Estado` AS `Estado` from (((((((`comprobantespago` `cp` join `tiposcomprobante` `tc` on((`tc`.`IdTipoComprobante` = `cp`.`IdTipoComprobante`))) join `contratantes` `c` on((`c`.`IdContratante` = `cp`.`IdContratante`))) left join `contratantedirecciones` `cd` on(((`cd`.`IdContratante` = `cp`.`IdContratante`) and (`cd`.`IdDireccion` = `cp`.`IdDireccion`)))) left join `proyectos` `p` on((`p`.`IdProyecto` = `cp`.`IdProyecto`))) left join `comprobanteconceptos` `cc` on((`cc`.`IdComprobante` = `cp`.`IdComprobante`))) left join `notascredito` `nc` on((`nc`.`IdComprobanteNC` = `cp`.`IdComprobante`))) left join `vistaestadofacturacion` `ve` on(((`ve`.`Serie` = `cp`.`Serie`) and (`ve`.`Correlativo` = `cp`.`Correlativo`) and (`ve`.`FechaEmision` = `cp`.`FechaEmision`) and (`ve`.`Tipo` = (case when (`tc`.`CodigoSunat` = '01') then 'FACTURA' when (`tc`.`CodigoSunat` = '07') then 'NOTA DE CREDITO' else `tc`.`Descripcion` end))))) */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;

--
-- Final view structure for view `vistaestadofacturacion`
--

/*!50001 DROP VIEW IF EXISTS `vistaestadofacturacion`*/;
/*!50001 SET @saved_cs_client          = @@character_set_client */;
/*!50001 SET @saved_cs_results         = @@character_set_results */;
/*!50001 SET @saved_col_connection     = @@collation_connection */;
/*!50001 SET character_set_client      = utf8mb4 */;
/*!50001 SET character_set_results     = utf8mb4 */;
/*!50001 SET collation_connection      = utf8mb4_0900_ai_ci */;
/*!50001 CREATE ALGORITHM=UNDEFINED */
/*!50013 DEFINER=`root`@`%` SQL SECURITY DEFINER */
/*!50001 VIEW `vistaestadofacturacion` AS select `base`.`Tipo` AS `Tipo`,`base`.`Serie` AS `Serie`,`base`.`Correlativo` AS `Correlativo`,`base`.`FechaEmision` AS `FechaEmision`,`base`.`RUC` AS `RUC`,`base`.`Contratante` AS `Contratante`,`base`.`Proyecto` AS `Proyecto`,`base`.`ValorVenta` AS `ValorVenta`,`base`.`IGV` AS `IGV`,`base`.`Total` AS `Total`,(case when (`base`.`CodigoSunat` = '01') then `base`.`Detraccion` else NULL end) AS `MontoDetraccion`,(case when (`base`.`CodigoSunat` = '01') then (case when (`base`.`TieneNCAnulacion` = 1) then 0.00 else greatest((`base`.`MontoBrutoAjustado` - `base`.`Detraccion`),0.00) end) else NULL end) AS `DepositoAEfectuar`,(case when (`base`.`CodigoSunat` = '01') then `base`.`TotalPagado` else NULL end) AS `DepositoBanco`,(case when (`base`.`CodigoSunat` = '01') then `base`.`FechasAbono` else NULL end) AS `FechaAbono`,(case when (`base`.`CodigoSunat` = '01') then `base`.`Bancos` else NULL end) AS `Banco`,(case when (`base`.`CodigoSunat` = '01') then greatest(((case when (`base`.`TieneNCAnulacion` = 1) then 0.00 else greatest((`base`.`MontoBrutoAjustado` - `base`.`Detraccion`),0.00) end) - (`base`.`TotalPagado` + `base`.`TotalRegularizado`)),0.00) else NULL end) AS `Saldo`,(case when (`base`.`CodigoSunat` = '07') then 'NOTA_CREDITO' when (`base`.`TieneNCAnulacion` = 1) then 'ANULADA' when (abs(((`base`.`TotalPagado` + `base`.`TotalRegularizado`) - greatest((`base`.`MontoBrutoAjustado` - `base`.`Detraccion`),0.00))) <= 0.01) then 'PAGADO' when (abs(((`base`.`TotalPagado` + `base`.`TotalRegularizado`) - greatest((`base`.`MontoBrutoAjustado` - `base`.`Detraccion`),0.00))) <= 1.00) then 'PAGADO_TOLERANCIA' when ((`base`.`TotalRegularizado` = 0) and (`base`.`Detraccion` > 0) and (abs((`base`.`TotalPagado` - `base`.`MontoBrutoAjustado`)) <= 0.01)) then 'PAGADO_SIN_DESCONTAR_DETRACCION' when ((`base`.`TotalPagado` + `base`.`TotalRegularizado`) > (greatest((`base`.`MontoBrutoAjustado` - `base`.`Detraccion`),0.00) + 1.00)) then 'SOBREPAGO' when ((`base`.`TotalPagado` + `base`.`TotalRegularizado`) <= 0.01) then 'SIN_PAGO' else 'PARCIAL' end) AS `Estado`,(case when (`base`.`CodigoSunat` = '07') then `base`.`ObservacionNC` when (`base`.`CodigoSunat` = '01') then nullif(concat_ws(' | ',nullif(`base`.`ObservacionFactura`,''),nullif(`base`.`ObservacionRegularizacion`,'')),'') else NULL end) AS `Observacion` from (select `cp`.`IdComprobante` AS `IdComprobante`,`tc`.`CodigoSunat` AS `CodigoSunat`,(case `tc`.`CodigoSunat` when '01' then 'FACTURA' when '07' then 'NOTA DE CREDITO' else `tc`.`Descripcion` end) AS `Tipo`,`cp`.`Serie` AS `Serie`,`cp`.`Correlativo` AS `Correlativo`,`cp`.`FechaEmision` AS `FechaEmision`,`c`.`NroDocumento` AS `RUC`,`c`.`NombreEmpresa` AS `Contratante`,`p`.`Nombre` AS `Proyecto`,`cp`.`ValorVenta` AS `ValorVenta`,`cp`.`IGV` AS `IGV`,`cp`.`Total` AS `Total`,coalesce(`d`.`MontoDetraccion`,0.00) AS `Detraccion`,coalesce(`nc`.`EfectoMonetarioNC`,0.00) AS `EfectoMonetarioNC`,coalesce(`nc`.`TieneNCAnulacion`,0) AS `TieneNCAnulacion`,greatest((`cp`.`Total` - coalesce(`nc`.`EfectoMonetarioNC`,0.00)),0.00) AS `MontoBrutoAjustado`,coalesce(`pg`.`TotalPagado`,0.00) AS `TotalPagado`,`pg`.`FechasAbono` AS `FechasAbono`,`pg`.`Bancos` AS `Bancos`,coalesce(`reg`.`TotalRegularizado`,0.00) AS `TotalRegularizado`,`reg`.`ObservacionRegularizacion` AS `ObservacionRegularizacion`,`ncf`.`ObservacionFactura` AS `ObservacionFactura`,`ncnc`.`ObservacionNC` AS `ObservacionNC` from (((((((((`comprobantespago` `cp` join `tiposcomprobante` `tc` on(((`tc`.`IdTipoComprobante` = `cp`.`IdTipoComprobante`) and (`tc`.`CodigoSunat` in ('01','07'))))) join `contratantes` `c` on((`c`.`IdContratante` = `cp`.`IdContratante`))) left join `proyectos` `p` on((`p`.`IdProyecto` = `cp`.`IdProyecto`))) left join `detracciones` `d` on((`d`.`IdComprobante` = `cp`.`IdComprobante`))) left join (select `pf`.`IdComprobante` AS `IdComprobante`,round(sum(`pf`.`MontoAplicado`),2) AS `TotalPagado`,group_concat(distinct date_format(`db`.`FechaAbono`,'%d/%m/%Y') order by `db`.`FechaAbono` ASC separator ' | ') AS `FechasAbono`,group_concat(distinct (case `db`.`IdBanco` when 1 then 'BCP' when 2 then 'BBVA' when 3 then 'IBK' when 4 then 'BN' when 5 then 'OTRO' else concat('BANCO ',`db`.`IdBanco`) end) order by `db`.`IdBanco` ASC separator ' | ') AS `Bancos` from (`pagosfactura` `pf` join `depositosbanco` `db` on((`db`.`IdDepositoBancario` = `pf`.`IdDepositoBancario`))) group by `pf`.`IdComprobante`) `pg` on((`pg`.`IdComprobante` = `cp`.`IdComprobante`))) left join (select `r`.`IdComprobante` AS `IdComprobante`,round(sum(`r`.`MontoRegularizado`),2) AS `TotalRegularizado`,group_concat((case `r`.`TipoRegularizacion` when 'LIQUIDACION' then concat('SALDO REGULARIZADO POR DOCUMENTO DE LIQUIDACION',(case when (`r`.`HipervinculoDocumento` is not null) then ' [DOCUMENTO REGISTRADO]' else '' end)) else concat('REGULARIZACION ',`r`.`TipoRegularizacion`) end) order by `r`.`IdRegularizacion` ASC separator ' | ') AS `ObservacionRegularizacion` from `regularizacionesfactura` `r` where (`r`.`Estado` = 'REGISTRADA') group by `r`.`IdComprobante`) `reg` on((`reg`.`IdComprobante` = `cp`.`IdComprobante`))) left join (select `n`.`IdComprobanteReferencia` AS `IdComprobanteReferencia`,max((case when (`n`.`TipoAfectacion` = 'ANULACION') then 1 else 0 end)) AS `TieneNCAnulacion`,sum((case when ((`n`.`AfectaSaldo` = 1) and (`n`.`TipoAfectacion` <> 'ANULACION')) then `cpnc`.`Total` else 0.00 end)) AS `EfectoMonetarioNC` from (`notascredito` `n` join `comprobantespago` `cpnc` on((`cpnc`.`IdComprobante` = `n`.`IdComprobanteNC`))) group by `n`.`IdComprobanteReferencia`) `nc` on((`nc`.`IdComprobanteReferencia` = `cp`.`IdComprobante`))) left join (select `n`.`IdComprobanteReferencia` AS `IdComprobanteReferencia`,group_concat(distinct (case when (`n`.`TipoAfectacion` = 'ANULACION') then concat('FACTURA ANULADA POR NC ',`cpnc`.`Serie`,'-',`cpnc`.`Correlativo`) else concat('FACTURA AFECTADA POR NC ',`cpnc`.`Serie`,'-',`cpnc`.`Correlativo`,' - ',`n`.`TipoAfectacion`) end) order by `cpnc`.`FechaEmision` ASC,`cpnc`.`IdComprobante` ASC separator ' | ') AS `ObservacionFactura` from (`notascredito` `n` join `comprobantespago` `cpnc` on((`cpnc`.`IdComprobante` = `n`.`IdComprobanteNC`))) group by `n`.`IdComprobanteReferencia`) `ncf` on((`ncf`.`IdComprobanteReferencia` = `cp`.`IdComprobante`))) left join (select `n`.`IdComprobanteNC` AS `IdComprobanteNC`,(case when (`n`.`TipoAfectacion` = 'ANULACION') then concat('NC ANULA FACTURA ',`f`.`Serie`,'-',`f`.`Correlativo`) else concat('NC APLICA A FACTURA ',`f`.`Serie`,'-',`f`.`Correlativo`,' - ',`n`.`TipoAfectacion`) end) AS `ObservacionNC` from (`notascredito` `n` join `comprobantespago` `f` on((`f`.`IdComprobante` = `n`.`IdComprobanteReferencia`)))) `ncnc` on((`ncnc`.`IdComprobanteNC` = `cp`.`IdComprobante`)))) `base` */;
/*!50001 SET character_set_client      = @saved_cs_client */;
/*!50001 SET character_set_results     = @saved_cs_results */;
/*!50001 SET collation_connection      = @saved_col_connection */;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2026-11-19 17:41:41
