-- Archivo SQL final 
-- PRY2205_EFT_ENTREGA_FINAL.sql
-- Ordenado por usuario:
-- 1. SYSTEM / SYS
-- 2. C##PRY2205_EFT_DES
-- 3. C##PRY2205_EFT
-- 4. C##PRY2205_EFT_CON

-- =========================================================
-- USUARIO: SYSTEM / SYS
-- Seguridad: usuarios, roles y privilegios
-- =========================================================

SHOW USER;

CREATE USER C##PRY2205_EFT
IDENTIFIED BY "DbSeguraAA22"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA 10M ON USERS;

CREATE USER C##PRY2205_EFT_DES
IDENTIFIED BY "DevSeguroBB33"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA 10M ON USERS;

CREATE USER C##PRY2205_EFT_CON
IDENTIFIED BY "ConsultaCC44"
DEFAULT TABLESPACE USERS
TEMPORARY TABLESPACE TEMP
QUOTA 10M ON USERS;

CREATE ROLE C##PRY2205_ROL_D;
CREATE ROLE C##PRY2205_ROL_C;

GRANT CREATE SESSION TO C##PRY2205_EFT;
GRANT CREATE TABLE TO C##PRY2205_EFT;
GRANT CREATE VIEW TO C##PRY2205_EFT;
GRANT CREATE SEQUENCE TO C##PRY2205_EFT;
GRANT CREATE SYNONYM TO C##PRY2205_EFT;
GRANT CREATE PUBLIC SYNONYM TO C##PRY2205_EFT;
GRANT CREATE INDEX TO C##PRY2205_EFT;

GRANT CREATE SESSION TO C##PRY2205_EFT_DES;
GRANT CREATE VIEW TO C##PRY2205_EFT_DES;
GRANT CREATE SEQUENCE TO C##PRY2205_EFT_DES;
GRANT CREATE PROCEDURE TO C##PRY2205_EFT_DES;

GRANT CREATE SESSION TO C##PRY2205_EFT_CON;

GRANT C##PRY2205_ROL_D TO C##PRY2205_EFT_DES;
GRANT C##PRY2205_ROL_C TO C##PRY2205_EFT_CON;

-- =========================================================
-- USUARIO: C##PRY2205_EFT_DES
-- Vista: VW_ANALISIS_DEUDORES_PERIODO
-- =========================================================

SHOW USER;

CREATE OR REPLACE VIEW VW_ANALISIS_DEUDORES_PERIODO AS
SELECT
    TO_CHAR(d.numrun) || '-' || d.dvrun AS rut_deudor,
    INITCAP(d.pnombre) || ' ' ||
    NVL(INITCAP(d.snombre) || ' ', '') ||
    INITCAP(d.appaterno) || ' ' ||
    INITCAP(d.apmaterno) AS nombre_deudor,
    COUNT(ct.nro_cuota) AS total_cuotas,
    ROUND(AVG(ct.valor_cuota), 0) AS promedio_valor_cuotas,
    TO_CHAR(MIN(ct.fecha_venc_cuota), 'DD/MM/YYYY') AS fecha_mas_antigua,
    NVL(TO_CHAR(d.fono_contacto), 'Sin Información') AS telefono,
    UPPER(o.nombre_prof_ofic) AS ocupacion,
    td.cupo_disp_compra
FROM deudor d
INNER JOIN ocupacion o
    ON d.cod_ocupacion = o.cod_ocupacion
INNER JOIN tarjeta_deudor td
    ON d.numrun = td.numrun
INNER JOIN cuota_tarjetas ct
    ON td.nro_tarjeta = ct.nro_tarjeta
WHERE UPPER(o.nombre_prof_ofic) <> 'INGENIERO'
AND EXTRACT(YEAR FROM ct.fecha_venc_cuota) = EXTRACT(YEAR FROM SYSDATE) - 1
GROUP BY
    d.numrun,
    d.dvrun,
    d.pnombre,
    d.snombre,
    d.appaterno,
    d.apmaterno,
    d.fono_contacto,
    o.nombre_prof_ofic,
    td.cupo_disp_compra
HAVING AVG(ct.valor_cuota) < (
    SELECT MAX(promedio_general)
    FROM (
        SELECT AVG(valor_cuota) AS promedio_general
        FROM cuota_tarjetas
        GROUP BY nro_tarjeta
    )
)
ORDER BY total_cuotas ASC, cupo_disp_compra ASC;

GRANT SELECT ON VW_ANALISIS_DEUDORES_PERIODO TO C##PRY2205_EFT_CON;

SELECT * FROM VW_ANALISIS_DEUDORES_PERIODO;

-- =========================================================
-- USUARIO: C##PRY2205_EFT
-- Tabla final + índice + explain plan
-- =========================================================

SHOW USER;

CREATE SEQUENCE SEQ_T_ANALISIS
START WITH 1
INCREMENT BY 1
NOCACHE
NOCYCLE;

DELETE FROM T_ANALISIS_TARJETAS;

INSERT INTO T_ANALISIS_TARJETAS
(
    NUM_ANALISIS,
    NRO_TARJETA,
    TOTAL_CUOTAS,
    MONTO_TOTAL_TRANSA,
    FECHA_TRANSACCION,
    DIRECCION,
    MONTO_REAJUSTADO
)
SELECT
    ROWNUM,
    A.NRO_TARJETA,
    A.TOTAL_CUOTAS,
    A.MONTO_TOTAL_TRANSA,
    A.FECHA_TRANSACCION,
    A.DIRECCION,
    A.MONTO_REAJUSTADO
FROM (
    SELECT
        ttd.NRO_TARJETA,
        (
            SELECT COUNT(*)
            FROM CUOTA_TARJETAS ct
            WHERE ct.NRO_TARJETA = ttd.NRO_TARJETA
        ) AS TOTAL_CUOTAS,
        SUM(ttd.MONTO_TOTAL_TRANSACCION) AS MONTO_TOTAL_TRANSA,
        TO_CHAR(MAX(ttd.FECHA_TRANSACCION), 'DD/MM/YYYY') AS FECHA_TRANSACCION,
        INITCAP(s.DIRECCION) AS DIRECCION,
        ROUND(
            SUM(ttd.MONTO_TOTAL_TRANSACCION) *
            (
                1 +
                CASE
                    WHEN SUM(ttd.MONTO_TOTAL_TRANSACCION) BETWEEN 200000 AND 300000 THEN 0.05
                    WHEN SUM(ttd.MONTO_TOTAL_TRANSACCION) BETWEEN 300001 AND 500000 THEN 0.07
                    ELSE 0
                END
            ),
            0
        ) AS MONTO_REAJUSTADO
    FROM TRANSACCION_TARJETA_DEUDOR ttd
    INNER JOIN SUCURSAL s
        ON ttd.ID_SUCURSAL = s.ID_SUCURSAL
    WHERE TRIM(UPPER(s.DIRECCION)) LIKE 'A%'
    GROUP BY
        ttd.NRO_TARJETA,
        s.DIRECCION
    HAVING SUM(ttd.MONTO_TOTAL_TRANSACCION) >= 200000
) A;

COMMIT;

SELECT * FROM T_ANALISIS_TARJETAS;

CREATE INDEX IDX_TTD_SUCURSAL_MONTO
ON TRANSACCION_TARJETA_DEUDOR
(
    ID_SUCURSAL,
    MONTO_TOTAL_TRANSACCION
);

EXPLAIN PLAN FOR
SELECT
    ttd.NRO_TARJETA,
    s.DIRECCION,
    SUM(ttd.MONTO_TOTAL_TRANSACCION) AS TOTAL
FROM TRANSACCION_TARJETA_DEUDOR ttd
INNER JOIN SUCURSAL s
    ON ttd.ID_SUCURSAL = s.ID_SUCURSAL
WHERE TRIM(UPPER(s.DIRECCION)) LIKE 'A%'
GROUP BY
    ttd.NRO_TARJETA,
    s.DIRECCION
HAVING SUM(ttd.MONTO_TOTAL_TRANSACCION) >= 200000;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY());

-- =========================================================
-- USUARIO: C##PRY2205_EFT_CON
-- Validación final
-- =========================================================

SHOW USER;

SELECT * FROM VW_ANALISIS_DEUDORES_PERIODO;
SELECT * FROM T_ANALISIS_TARJETAS;

-- FIN
