-- Caso 1. Bonificaciones por ticket y antigüedad

CREATE OR REPLACE SYNONYM syn_trabajador FOR trabajador;
CREATE OR REPLACE SYNONYM syn_bono_antiguedad FOR bono_antiguedad;
CREATE OR REPLACE SYNONYM syn_tickets_concierto FOR tickets_concierto;

-- Si la antigüedad queda fuera de los tramos configurados, se aplica un bono de 0 %.
INSERT INTO detalle_bonificaciones_trabajador (
    num, rut, nombre_trabajador, sueldo_base, num_ticket,
    direccion, sistema_salud, monto, bonif_x_ticket,
    simulacion_x_ticket, simulacion_antiguedad
)
SELECT seq_det_bonif.NEXTVAL,
       datos.rut,
       datos.nombre_trabajador,
       datos.sueldo_base,
       datos.num_ticket,
       datos.direccion,
       datos.sistema_salud,
       datos.monto,
       datos.bonif_x_ticket,
       datos.sueldo_base + datos.bonif_x_ticket,
       datos.simulacion_antiguedad
FROM (
    SELECT TO_CHAR(t.numrut) || '-' || t.dvrut AS rut,
           INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno)
               AS nombre_trabajador,
           t.sueldo_base,
           NVL(TO_CHAR(tc.nro_ticket), 'No hay info') AS num_ticket,
           t.direccion,
           i.nombre_isapre AS sistema_salud,
           NVL(tc.monto_ticket, 0) AS monto,
           ROUND(CASE
               WHEN tc.monto_ticket > 100000 THEN tc.monto_ticket * 0.07
               WHEN tc.monto_ticket > 50000  THEN tc.monto_ticket * 0.05
               ELSE 0
           END) AS bonif_x_ticket,
           ROUND(t.sueldo_base * (1 + NVL(ba.porcentaje, 0)))
               AS simulacion_antiguedad
    FROM syn_trabajador t
    JOIN isapre i ON i.cod_isapre = t.cod_isapre
    LEFT JOIN syn_tickets_concierto tc ON tc.numrut_t = t.numrut
    LEFT JOIN syn_bono_antiguedad ba
        ON TRUNC(MONTHS_BETWEEN(TRUNC(SYSDATE), t.fecing) / 12)
           BETWEEN ba.limite_inferior AND ba.limite_superior
    WHERE i.porc_descto_isapre > 4
      AND TRUNC(MONTHS_BETWEEN(TRUNC(SYSDATE), t.fecnac) / 12) < 50
) datos;

COMMIT;

SELECT d.num,
       d.rut,
       d.nombre_trabajador,
       TO_CHAR(d.sueldo_base, 'FM$999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS sueldo_base,
       d.num_ticket,
       d.direccion,
       d.sistema_salud,
       TO_CHAR(d.monto, 'FM$999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS monto,
       TO_CHAR(d.bonif_x_ticket, 'FM$999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS bonif_x_ticket,
       TO_CHAR(d.simulacion_x_ticket, 'FM$999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS simulacion_x_ticket,
       TO_CHAR(d.simulacion_antiguedad, 'FM$999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS simulacion_antiguedad
FROM detalle_bonificaciones_trabajador d
ORDER BY (d.monto + 0) DESC, d.nombre_trabajador ASC;

-- Caso 2. Vista de solo lectura para aumentos por estudios

CREATE OR REPLACE SYNONYM syn_bono_escolar FOR bono_escolar;

CREATE OR REPLACE VIEW v_aumentos_estudios AS
SELECT TO_CHAR(t.numrut, 'FM999G999G990', 'NLS_NUMERIC_CHARACTERS = '',.''')
           AS rut_trabajador,
       INITCAP(t.nombre || ' ' || t.appaterno || ' ' || t.apmaterno)
           AS trabajador,
       UPPER(be.descrip) AS descrip,
       TO_CHAR(be.porc_bono, 'FM0000000') AS pct_estudios,
       t.sueldo_base AS sueldo_actual,
       ROUND(t.sueldo_base * be.porc_bono / 100) AS aumento,
       TO_CHAR(
           ROUND(t.sueldo_base * (1 + be.porc_bono / 100)),
           'FM$999G999G990',
           'NLS_NUMERIC_CHARACTERS = '',.'''
       ) AS sueldo_aumentado
FROM syn_trabajador t
JOIN syn_bono_escolar be ON be.id_escolar = t.id_escolaridad_t
LEFT JOIN tipo_trabajador tt ON tt.id_categoria = t.id_categoria_t
WHERE UPPER(tt.desc_categoria) = 'CAJERO'
   OR EXISTS (
       SELECT 1
       FROM asignacion_familiar af
       WHERE af.numrut_t = t.numrut
       GROUP BY af.numrut_t
       HAVING COUNT(*) BETWEEN 1 AND 2
   )
WITH READ ONLY;

SELECT *
FROM v_aumentos_estudios
ORDER BY pct_estudios ASC, trabajador ASC;

-- Caso 2. Planes de ejecución antes y después de crear los índices

EXPLAIN PLAN SET STATEMENT_ID = 'S7_DIRECTO_ANTES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY t.nombre;

EXPLAIN PLAN SET STATEMENT_ID = 'S7_UPPER_ANTES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY t.nombre;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_DIRECTO_ANTES', 'TYPICAL'));

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_UPPER_ANTES', 'TYPICAL'));

CREATE INDEX idx_trabajador_apm
ON trabajador (apmaterno);

CREATE INDEX idx_trabajador_apm_2
ON trabajador (UPPER(apmaterno));

EXPLAIN PLAN SET STATEMENT_ID = 'S7_DIRECTO_DESPUES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE t.apmaterno = 'CASTILLO'
ORDER BY t.nombre;

EXPLAIN PLAN SET STATEMENT_ID = 'S7_UPPER_DESPUES' FOR
SELECT t.numrut, t.fecnac, t.nombre, t.appaterno, t.apmaterno
FROM trabajador t
JOIN isapre i ON i.cod_isapre = t.cod_isapre
WHERE UPPER(t.apmaterno) = 'CASTILLO'
ORDER BY t.nombre;

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_DIRECTO_DESPUES', 'TYPICAL'));

SELECT plan_table_output
FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'S7_UPPER_DESPUES', 'TYPICAL'));

SELECT DISTINCT statement_id, operation, options, object_name
FROM plan_table;
