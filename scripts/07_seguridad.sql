-- =====================================================================
--  SOLO NODO 1 (LA PAZ): REGISTRO DE TRABAJADORES Y CONTROL DE ACCESO
--  - trabajadores: quien puede usar el sistema, con que rol y desde que IP
--  - accesos:      bitacora de auditoria (permitidos y denegados)
--  - verificar_acceso(): procedimiento que valida usuario, clave e IP
--  Se puede ejecutar varias veces sin duplicar nada (idempotente).
-- =====================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto;   -- crypt() / gen_salt(): claves cifradas

CREATE TABLE IF NOT EXISTS trabajadores (
    usuario       varchar(30)  PRIMARY KEY,
    nombre        varchar(100) NOT NULL,
    clave_hash    text         NOT NULL,            -- nunca se guarda la clave en texto
    rol           varchar(15)  NOT NULL CHECK (rol IN ('ADMIN','OPERADOR','COORDINADOR','ANALISTA')),
    nodo_id       int          CHECK (nodo_id BETWEEN 1 AND 6),
    ip_permitida  varchar(45),                       -- NULL = cualquier computadora
    activo        boolean      NOT NULL DEFAULT true,
    creado        timestamp    NOT NULL DEFAULT now(),
    ultimo_acceso timestamp,
    CONSTRAINT chk_operador_con_nodo CHECK (rol <> 'OPERADOR' OR nodo_id IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS accesos (
    id_acceso  bigserial    PRIMARY KEY,
    fecha_hora timestamp    NOT NULL DEFAULT now(),
    usuario    varchar(30)  NOT NULL,
    ip         varchar(200),
    equipo     varchar(100),
    accion     varchar(120) NOT NULL,
    resultado  varchar(10)  NOT NULL CHECK (resultado IN ('PERMITIDO','DENEGADO','INFO')),
    motivo     text
);
CREATE INDEX IF NOT EXISTS idx_accesos_fecha ON accesos (fecha_hora DESC);

-- ---------- Trabajadores iniciales (clave inicial: bolivia2026; admin: admin123) ----------
INSERT INTO trabajadores (usuario, nombre, clave_hash, rol, nodo_id) VALUES
  ('admin',    'Administrador del sistema',          crypt('admin123',    gen_salt('bf')), 'ADMIN',       NULL),
  ('sergio',   'Estaca Paco Sergio',                 crypt('bolivia2026', gen_salt('bf')), 'ADMIN',       NULL),
  ('angelica', 'Aguilera Malale Angelica Alejandra', crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    5),
  ('ana',      'Añez Moreno Ana Carolina',           crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    2),
  ('daniel',   'Candia Garvizu Daniel Esteban',      crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    3),
  ('annett',   'Cruz Rojas Annett Alejandra',        crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    4),
  ('brayan',   'Lopez Rodriguez Brayan',             crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    6),
  ('roberto',  'Torrez Escalante Roberto',           crypt('bolivia2026', gen_salt('bf')), 'OPERADOR',    4),
  ('luis',     'Vallejos Aquino Luis Miguel',        crypt('bolivia2026', gen_salt('bf')), 'ANALISTA',    NULL),
  ('carlos',   'Villagra Siles Carlos Andres',       crypt('bolivia2026', gen_salt('bf')), 'COORDINADOR', NULL)
ON CONFLICT (usuario) DO NOTHING;

-- =====================================================================
--  verificar_acceso: valida al trabajador y deja constancia en la bitacora.
--  p_ips: IPs de la computadora que intenta entrar (NULL = no verificar IP)
-- =====================================================================
CREATE OR REPLACE FUNCTION verificar_acceso(p_usuario text, p_clave text, p_ips text[],
                                            p_equipo text, p_accion text)
RETURNS TABLE (resultado text, nombre text, rol text, nodo_id int, motivo text)
LANGUAGE plpgsql AS $$
#variable_conflict use_column
DECLARE
    t        trabajadores%ROWTYPE;
    v_motivo text;
BEGIN
    SELECT * INTO t FROM trabajadores WHERE trabajadores.usuario = lower(p_usuario);
    IF NOT FOUND THEN
        v_motivo := 'Usuario no registrado';
    ELSIF NOT t.activo THEN
        v_motivo := 'Usuario dado de baja';
    ELSIF t.clave_hash <> crypt(p_clave, t.clave_hash) THEN
        v_motivo := 'Clave incorrecta';
    ELSIF t.ip_permitida IS NOT NULL AND p_ips IS NOT NULL
          AND NOT (t.ip_permitida::text = ANY (p_ips)) THEN
        v_motivo := 'Computadora no autorizada (IP permitida: ' || t.ip_permitida || ')';
    END IF;

    INSERT INTO accesos (usuario, ip, equipo, accion, resultado, motivo)
    VALUES (lower(p_usuario), array_to_string(p_ips, ', '), p_equipo, p_accion,
            CASE WHEN v_motivo IS NULL THEN 'PERMITIDO' ELSE 'DENEGADO' END, v_motivo);

    IF v_motivo IS NULL THEN
        UPDATE trabajadores SET ultimo_acceso = now() WHERE trabajadores.usuario = t.usuario;
        RETURN QUERY SELECT 'PERMITIDO'::text, t.nombre::text, t.rol::text, t.nodo_id, NULL::text;
    ELSE
        RETURN QUERY SELECT 'DENEGADO'::text, NULL::text, NULL::text, NULL::int, v_motivo;
    END IF;
END $$;

-- Registrar en la bitacora una accion de un trabajador ya identificado
CREATE OR REPLACE FUNCTION registrar_evento(p_usuario text, p_ip text, p_equipo text, p_accion text,
                                            p_resultado text DEFAULT 'PERMITIDO', p_motivo text DEFAULT NULL)
RETURNS void LANGUAGE sql AS $$
    INSERT INTO accesos (usuario, ip, equipo, accion, resultado, motivo)
    VALUES (lower(p_usuario), p_ip, p_equipo, p_accion, p_resultado, p_motivo);
$$;
