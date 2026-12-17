-- La app se vende completa (16-12-2026): ya no hay planes por mes.
--
--  * Prueba (plan 'gratis'): todo, con hasta 10 clientes y 1 cobrador.
--  * Comprada (plan 'premium', sin vencimiento): sin límite. La marca el
--    administrador cuando le pagan los RD$8,700.
--  * Las cuentas nuevas quedan aprobadas solas (entran solo con el correo).
--  * Se quita la verificación en dos pasos a todos (la app ya no la ofrece).
--  * Clientes de ejemplo (es_demo): a cada cuenta nueva le salen 6 para ver
--    cómo se ve la app. No cuentan para los 10 de la prueba (máximo 6).
--
-- Correr DESPUÉS de migracion_2026_11_02_gracia.sql.
-- Se puede correr más de una vez sin problema.

-- 1. Prueba y Comprada ------------------------------------------------------
update planes set nombre = 'Prueba', max_clientes = 10, max_cobradores = 1 where id = 'gratis';
update planes set nombre = 'Comprada', precio_mensual = 8700, max_clientes = null, max_cobradores = null
 where id = 'premium';

-- 2. Nadie espera aprobación ----------------------------------------------------
update ajustes_app set registro_requiere_aprobacion = false where id = 1;
update profiles set aprobado = true where not aprobado;

-- 3. Sin verificación en dos pasos ------------------------------------------
delete from auth.mfa_factors;

-- 4. Clientes de ejemplo ------------------------------------------------------
alter table clientes add column if not exists es_demo boolean not null default false;

create or replace function public.validar_limite_clientes() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  limite int := coalesce(public.limite_clientes(new.prestamista_id), 0);
  actuales int;
begin
  -- Un cliente nuevo siempre entra en la lista (no se crea ya archivado).
  if tg_op = 'INSERT' then
    new.archivado_en := null;
  end if;
  -- Un cliente de verdad no se vuelve de ejemplo (para saltarse el límite).
  if tg_op = 'UPDATE' and new.es_demo and not old.es_demo then
    raise exception 'Un cliente no se puede marcar como de ejemplo';
  end if;
  -- Al guardar cambios de un cliente que ya estaba en la lista, no se revisa.
  if tg_op = 'UPDATE' and not (old.archivado_en is not null and new.archivado_en is null) then
    return new;
  end if;
  if new.es_demo then
    -- Los de ejemplo no cuentan para el plan, pero son 6 como mucho.
    select count(*) into actuales from clientes
     where prestamista_id = new.prestamista_id and es_demo and id <> new.id;
    if actuales >= 6 then
      raise exception 'Ya tienes los clientes de ejemplo';
    end if;
    return new;
  end if;
  select count(*) into actuales from clientes
   where prestamista_id = new.prestamista_id and archivado_en is null
     and not es_demo and id <> new.id;
  if actuales >= limite then
    raise exception 'LIMITE_PLAN: tu plan permite % clientes', limite;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_limite_clientes on clientes;
create trigger trg_limite_clientes
  before insert or update of archivado_en, es_demo on clientes
  for each row execute function public.validar_limite_clientes();

