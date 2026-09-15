-- The Real SOPs core schema
-- Production-shaped first migration: tenants, immutable SOP versions, evidence,
-- deterministic evaluation, adjudication, notification outbox, and audit.
begin;

create extension if not exists pgcrypto;

create type public.member_role as enum ('owner','admin','reviewer','sop_owner','viewer');
create type public.sop_version_status as enum ('draft','approved','active','superseded','retired');
create type public.rule_tier as enum ('tier_1_deterministic','tier_2_semantic','tier_3_guidance');
create type public.rule_status as enum ('draft','shadow','active','contested','quarantined','retired');
create type public.job_status as enum ('queued','running','succeeded','retryable','dead_letter','cancelled');
create type public.finding_classification as enum ('behavior_deviation','document_drift','process_ambiguity','insufficient_evidence');
create type public.finding_status as enum ('draft','pending_review','confirmed','rejected','needs_evidence','resolved');
create type public.finding_severity as enum ('info','low','medium','high','critical');
create type public.evidence_source as enum ('sop_clause','interaction');
create type public.adjudication_decision as enum ('confirm','reject','mark_ambiguous','request_evidence','resolve');
create type public.delivery_status as enum ('pending','delivering','delivered','failed','cancelled');

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9]+(?:-[a-z0-9]+)*$'),
  created_by uuid references auth.users(id) on delete set null,
  agent_masking_enabled boolean not null default true,
  retention_days integer not null default 365 check (retention_days between 1 and 3650),
  redaction_policy_version text not null default 'pii-v1',
  drift_window_days integer not null default 90 check (drift_window_days between 7 and 365),
  drift_observation_cap integer not null default 100 check (drift_observation_cap between 10 and 10000),
  minimum_drift_observations integer not null default 20 check (minimum_drift_observations between 5 and 1000),
  alert_precision_threshold numeric(5,4) not null default 0.9500 check (alert_precision_threshold between 0.95 and 1),
  warning_tolerance numeric(5,4) not null default 0.1000 check (warning_tolerance between 0 and 1),
  critical_tolerance numeric(5,4) not null default 0.2000 check (critical_tolerance between warning_tolerance and 1),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.memberships (
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role public.member_role not null default 'viewer',
  created_at timestamptz not null default now(),
  created_by uuid references auth.users(id) on delete set null,
  primary key (tenant_id, user_id)
);
create index memberships_user_idx on public.memberships(user_id, tenant_id);

create table public.sop_documents (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 240),
  description text,
  owner_user_id uuid references auth.users(id) on delete set null,
  source_kind text not null default 'manual',
  source_external_id text,
  active_version_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  unique (id, tenant_id),
  unique nulls not distinct (tenant_id, source_kind, source_external_id)
);
create index sop_documents_tenant_idx on public.sop_documents(tenant_id, updated_at desc);

create table public.sop_versions (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  sop_document_id uuid not null,
  version_number integer not null check (version_number > 0),
  status public.sop_version_status not null default 'draft',
  source_uri text,
  storage_path text,
  normalized_sha256 text not null check (normalized_sha256 ~ '^[a-f0-9]{64}$'),
  effective_from timestamptz,
  approved_at timestamptz,
  approved_by uuid references auth.users(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  foreign key (sop_document_id, tenant_id) references public.sop_documents(id, tenant_id) on delete cascade,
  unique (sop_document_id, version_number),
  unique (tenant_id, normalized_sha256),
  unique (id, tenant_id),
  unique (id, sop_document_id)
);
create unique index sop_one_active_version_idx on public.sop_versions(sop_document_id) where status='active';
alter table public.sop_documents
  add constraint sop_documents_active_version_fk
  foreign key (active_version_id, id) references public.sop_versions(id, sop_document_id)
  deferrable initially deferred;

create table public.sop_clauses (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  sop_version_id uuid not null,
  ordinal integer not null check (ordinal > 0),
  stable_key text not null check (char_length(stable_key) between 1 and 160),
  heading text,
  body text not null check (char_length(body) > 0),
  locator jsonb not null default '{}'::jsonb,
  body_sha256 text not null check (body_sha256 ~ '^[a-f0-9]{64}$'),
  created_at timestamptz not null default now(),
  foreign key (sop_version_id, tenant_id) references public.sop_versions(id, tenant_id) on delete cascade,
  unique (sop_version_id, ordinal),
  unique (sop_version_id, stable_key),
  unique (id, tenant_id)
);
create index sop_clauses_version_idx on public.sop_clauses(tenant_id, sop_version_id, ordinal);

create table public.rulesets (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  sop_document_id uuid not null,
  sop_version_id uuid not null,
  version_number integer not null check (version_number > 0),
  name text not null,
  status public.rule_status not null default 'draft',
  evaluator_version text not null,
  activated_at timestamptz,
  activated_by uuid references auth.users(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  foreign key (sop_document_id, tenant_id) references public.sop_documents(id, tenant_id) on delete cascade,
  foreign key (sop_version_id, sop_document_id) references public.sop_versions(id, sop_document_id),
  unique (sop_document_id, version_number),
  unique (id, tenant_id)
);
create unique index rulesets_one_active_idx on public.rulesets(sop_document_id) where status='active';

create table public.rules (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  ruleset_id uuid not null,
  sop_clause_id uuid not null,
  stable_key text not null,
  title text not null,
  description text,
  tier public.rule_tier not null,
  status public.rule_status not null default 'draft',
  rule_kind text not null check (rule_kind in ('threshold','required_action','forbidden_action','evidence_presence','semantic','guidance')),
  definition jsonb not null,
  severity public.finding_severity not null default 'medium',
  calibrated_sample_size integer not null default 0 check (calibrated_sample_size >= 0),
  calibrated_true_positives integer not null default 0 check (calibrated_true_positives between 0 and calibrated_sample_size),
  calibrated_precision numeric(5,4) generated always as (
    case when calibrated_sample_size = 0 then null
         else calibrated_true_positives::numeric / calibrated_sample_size end
  ) stored,
  alert_enabled boolean not null default false,
  contested_at timestamptz,
  contested_by uuid references auth.users(id) on delete set null,
  contest_reason text,
  created_at timestamptz not null default now(),
  foreign key (ruleset_id, tenant_id) references public.rulesets(id, tenant_id) on delete cascade,
  foreign key (sop_clause_id, tenant_id) references public.sop_clauses(id, tenant_id),
  unique (ruleset_id, stable_key),
  unique (id, tenant_id),
  check (
    (tier='tier_1_deterministic' and rule_kind in ('threshold','required_action','forbidden_action','evidence_presence'))
    or (tier='tier_2_semantic' and rule_kind='semantic')
    or (tier='tier_3_guidance' and rule_kind='guidance')
  ),
  check (
    not alert_enabled or (
      tier='tier_1_deterministic'
      and status='active'
      and calibrated_sample_size > 0
      and calibrated_precision >= 0.9500
    )
  ),
  check (status not in ('contested','quarantined','retired') or not alert_enabled)
);
create index rules_ruleset_idx on public.rules(tenant_id, ruleset_id, status);

create table public.ingestion_sources (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  source_kind text not null,
  display_name text not null,
  status text not null default 'active' check (status in ('active','paused','error','revoked')),
  config_public jsonb not null default '{}'::jsonb,
  secret_reference text,
  last_sync_at timestamptz,
  created_at timestamptz not null default now(),
  unique (tenant_id, source_kind, display_name),
  unique (id, tenant_id)
);

create table public.interactions (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  ingestion_source_id uuid not null,
  external_id text not null,
  source_kind text not null,
  channel text,
  occurred_at timestamptz not null,
  subject_mask text not null,
  subject_reference_ciphertext text,
  redacted_content text not null,
  structured_facts jsonb not null default '{}'::jsonb,
  source_metadata jsonb not null default '{}'::jsonb,
  content_sha256 text not null check (content_sha256 ~ '^[a-f0-9]{64}$'),
  redaction_version text not null,
  redacted_at timestamptz not null,
  ingested_at timestamptz not null default now(),
  deleted_at timestamptz,
  foreign key (ingestion_source_id, tenant_id) references public.ingestion_sources(id, tenant_id),
  unique (tenant_id, ingestion_source_id, external_id),
  unique (id, tenant_id)
);
create index interactions_tenant_time_idx on public.interactions(tenant_id, occurred_at desc);

create table public.evaluation_jobs (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  interaction_id uuid not null,
  sop_version_id uuid not null,
  ruleset_id uuid not null,
  status public.job_status not null default 'queued',
  idempotency_key text not null check (idempotency_key ~ '^[a-f0-9]{64}$'),
  evaluator_version text not null,
  redaction_version text not null,
  prompt_version text not null default 'none',
  model_version text not null default 'none',
  attempt_count integer not null default 0 check (attempt_count >= 0),
  max_attempts integer not null default 5 check (max_attempts between 1 and 20),
  available_at timestamptz not null default now(),
  lease_expires_at timestamptz,
  started_at timestamptz,
  completed_at timestamptz,
  last_error_code text,
  last_error_safe text,
  result_summary jsonb,
  created_at timestamptz not null default now(),
  foreign key (interaction_id, tenant_id) references public.interactions(id, tenant_id),
  foreign key (sop_version_id, tenant_id) references public.sop_versions(id, tenant_id),
  foreign key (ruleset_id, tenant_id) references public.rulesets(id, tenant_id),
  unique (tenant_id, idempotency_key),
  unique (id, tenant_id)
);
create index evaluation_jobs_claim_idx on public.evaluation_jobs(status, available_at) where status in ('queued','retryable');

create table public.evaluation_attempts (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  evaluation_job_id uuid not null,
  attempt_number integer not null check (attempt_number > 0),
  worker_id text not null,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  outcome public.job_status,
  error_code text,
  error_safe text,
  telemetry jsonb not null default '{}'::jsonb,
  foreign key (evaluation_job_id, tenant_id) references public.evaluation_jobs(id, tenant_id) on delete cascade,
  unique (evaluation_job_id, attempt_number)
);

create table public.findings (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  evaluation_job_id uuid not null,
  interaction_id uuid not null,
  sop_version_id uuid not null,
  ruleset_id uuid not null,
  rule_id uuid not null,
  classification public.finding_classification not null,
  evidence_tier public.rule_tier not null,
  status public.finding_status not null default 'draft',
  severity public.finding_severity not null,
  title text not null,
  summary text not null,
  evidence_quality numeric(5,4) check (evidence_quality between 0 and 1),
  is_unconfirmed boolean not null default true,
  evaluator_version text not null,
  redaction_version text not null,
  prompt_version text not null default 'none',
  model_version text not null default 'none',
  detected_at timestamptz not null default now(),
  resolved_at timestamptz,
  latest_decision public.adjudication_decision,
  foreign key (evaluation_job_id, tenant_id) references public.evaluation_jobs(id, tenant_id),
  foreign key (interaction_id, tenant_id) references public.interactions(id, tenant_id),
  foreign key (sop_version_id, tenant_id) references public.sop_versions(id, tenant_id),
  foreign key (ruleset_id, tenant_id) references public.rulesets(id, tenant_id),
  foreign key (rule_id, tenant_id) references public.rules(id, tenant_id),
  unique (evaluation_job_id, rule_id),
  unique (id, tenant_id),
  check (evidence_tier='tier_1_deterministic' or is_unconfirmed),
  check (evidence_tier <> 'tier_3_guidance' or classification <> 'behavior_deviation')
);
create index findings_inbox_idx on public.findings(tenant_id, status, severity, detected_at desc);
create index findings_rule_time_idx on public.findings(tenant_id, rule_id, detected_at desc);

create table public.finding_evidence (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  finding_id uuid not null,
  source_type public.evidence_source not null,
  sop_clause_id uuid,
  interaction_id uuid,
  start_offset integer not null check (start_offset >= 0),
  end_offset integer not null check (end_offset > start_offset),
  excerpt text not null,
  locator jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  foreign key (finding_id, tenant_id) references public.findings(id, tenant_id) on delete cascade,
  foreign key (sop_clause_id, tenant_id) references public.sop_clauses(id, tenant_id),
  foreign key (interaction_id, tenant_id) references public.interactions(id, tenant_id),
  check (
    (source_type='sop_clause' and sop_clause_id is not null and interaction_id is null)
    or (source_type='interaction' and interaction_id is not null and sop_clause_id is null)
  )
);
create index finding_evidence_finding_idx on public.finding_evidence(tenant_id, finding_id, source_type);

create table public.adjudications (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  finding_id uuid not null,
  sequence_number integer not null check (sequence_number > 0),
  decision public.adjudication_decision not null,
  rationale text not null check (char_length(rationale) between 3 and 5000),
  decided_by uuid not null references auth.users(id),
  decided_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb,
  foreign key (finding_id, tenant_id) references public.findings(id, tenant_id),
  unique (finding_id, sequence_number)
);

create table public.drift_snapshots (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  rule_id uuid not null,
  segment_key text not null default 'all',
  window_ends_at timestamptz not null,
  window_days integer not null default 90,
  observation_cap integer not null default 100,
  eligible_n integer not null check (eligible_n >= 0),
  deviation_x integer not null check (deviation_x between 0 and eligible_n),
  posterior_alpha numeric not null generated always as (deviation_x + 0.5) stored,
  posterior_beta numeric not null generated always as (eligible_n - deviation_x + 0.5) stored,
  posterior_mean numeric generated always as ((deviation_x + 0.5) / (eligible_n + 1.0)) stored,
  interval_low numeric,
  interval_high numeric,
  label public.finding_severity,
  computed_at timestamptz not null default now(),
  foreign key (rule_id, tenant_id) references public.rules(id, tenant_id),
  unique (tenant_id, rule_id, segment_key, window_ends_at)
);

create table public.notification_endpoints (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  kind text not null check (kind in ('email','slack','webhook')),
  display_name text not null,
  destination_masked text not null,
  secret_reference text,
  minimum_severity public.finding_severity not null default 'high',
  enabled boolean not null default true,
  created_at timestamptz not null default now(),
  unique (id, tenant_id)
);

create table public.notification_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  finding_id uuid not null,
  endpoint_id uuid not null,
  deduplication_key text not null,
  delivery_status public.delivery_status not null default 'pending',
  eligibility_snapshot jsonb not null,
  attempt_count integer not null default 0,
  available_at timestamptz not null default now(),
  delivered_at timestamptz,
  last_error_safe text,
  created_at timestamptz not null default now(),
  foreign key (finding_id, tenant_id) references public.findings(id, tenant_id),
  foreign key (endpoint_id, tenant_id) references public.notification_endpoints(id, tenant_id),
  unique (tenant_id, deduplication_key)
);

create table public.circuit_breakers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  dependency_key text not null,
  state text not null default 'closed' check (state in ('closed','open','half_open')),
  failure_count integer not null default 0,
  opened_at timestamptz,
  retry_after timestamptz,
  reason_safe text,
  updated_at timestamptz not null default now(),
  unique (tenant_id, dependency_key)
);

create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete restrict,
  occurred_at timestamptz not null default now(),
  actor_user_id uuid references auth.users(id) on delete set null,
  actor_kind text not null check (actor_kind in ('user','service','system')),
  request_id text,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  reason text,
  before_safe jsonb,
  after_safe jsonb,
  metadata_safe jsonb not null default '{}'::jsonb,
  hash_chain_previous text,
  hash_chain_current text
);
create index audit_events_tenant_time_idx on public.audit_events(tenant_id, occurred_at desc, id);

-- Securely bootstrap the creator as owner before membership RLS applies.
create or replace function public.bootstrap_tenant_owner()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.created_by is not null then
    insert into public.memberships(tenant_id,user_id,role,created_by)
    values (new.id,new.created_by,'owner',new.created_by)
    on conflict (tenant_id,user_id) do nothing;
  end if;
  return new;
end $$;
create trigger tenants_bootstrap_owner after insert on public.tenants
for each row execute function public.bootstrap_tenant_owner();
revoke all on function public.bootstrap_tenant_owner() from public;

-- Membership helpers are SECURITY DEFINER to avoid recursive RLS on memberships.
create or replace function public.is_tenant_member(target_tenant uuid)
returns boolean language sql stable security definer set search_path=public
as $$ select exists (
  select 1 from public.memberships m
  where m.tenant_id=target_tenant and m.user_id=auth.uid()
) $$;

create or replace function public.has_tenant_role(target_tenant uuid, allowed public.member_role[])
returns boolean language sql stable security definer set search_path=public
as $$ select exists (
  select 1 from public.memberships m
  where m.tenant_id=target_tenant and m.user_id=auth.uid() and m.role=any(allowed)
) $$;

revoke all on function public.is_tenant_member(uuid) from public;
revoke all on function public.has_tenant_role(uuid, public.member_role[]) from public;
grant execute on function public.is_tenant_member(uuid) to authenticated;
grant execute on function public.has_tenant_role(uuid, public.member_role[]) to authenticated;

-- Release-gate invariants.
alter table public.rules add constraint rules_contest_forces_quarantine
check (contested_at is null or (status='quarantined' and not alert_enabled));
alter table public.findings add constraint findings_confirmed_is_not_unconfirmed
check (status <> 'confirmed' or not is_unconfirmed);

create or replace function public.protect_rule_calibration()
returns trigger language plpgsql as $$ begin
  if auth.role() <> 'service_role' and (
    new.calibrated_sample_size is distinct from old.calibrated_sample_size or
    new.calibrated_true_positives is distinct from old.calibrated_true_positives or
    new.alert_enabled is distinct from old.alert_enabled
  ) then raise exception 'calibration and alert eligibility are service-managed'; end if;
  if new.contested_at is not null then
    new.status := 'quarantined'; new.alert_enabled := false;
    if new.contested_by is null then new.contested_by := auth.uid(); end if;
  end if;
  return new;
end $$;
create trigger rules_protect_calibration before update on public.rules
for each row execute function public.protect_rule_calibration();

create or replace function public.protect_approved_sop_version()
returns trigger language plpgsql as $$ begin
  if old.status <> 'draft' then raise exception 'approved SOP versions are immutable'; end if;
  return case when tg_op='DELETE' then old else new end;
end $$;
create trigger sop_versions_approved_immutable before update or delete on public.sop_versions
for each row execute function public.protect_approved_sop_version();

create or replace function public.protect_approved_sop_clause()
returns trigger language plpgsql as $$ declare version_status public.sop_version_status; begin
  select status into version_status from public.sop_versions where id=old.sop_version_id;
  if version_status <> 'draft' then raise exception 'clauses of approved SOP versions are immutable'; end if;
  return case when tg_op='DELETE' then old else new end;
end $$;
create trigger sop_clauses_approved_immutable before update or delete on public.sop_clauses
for each row execute function public.protect_approved_sop_clause();

-- Generic immutability and tenant-id protections.
create or replace function public.reject_mutation()
returns trigger language plpgsql as $$ begin
  raise exception '% is append-only', tg_table_name;
end $$;

create or replace function public.prevent_tenant_change()
returns trigger language plpgsql as $$ begin
  if new.tenant_id <> old.tenant_id then raise exception 'tenant_id is immutable'; end if;
  return new;
end $$;

create trigger audit_events_append_only before update or delete on public.audit_events
for each row execute function public.reject_mutation();
create trigger adjudications_append_only before update or delete on public.adjudications
for each row execute function public.reject_mutation();
create trigger finding_evidence_append_only before update or delete on public.finding_evidence
for each row execute function public.reject_mutation();
create trigger evaluation_attempts_append_only before update or delete on public.evaluation_attempts
for each row execute function public.reject_mutation();

do $$ declare t text; begin
  foreach t in array array[
    'memberships','sop_documents','sop_versions','sop_clauses','rulesets','rules',
    'ingestion_sources','interactions','evaluation_jobs','evaluation_attempts',
    'findings','finding_evidence','adjudications','drift_snapshots',
    'notification_endpoints','notification_events','circuit_breakers'
  ] loop
    execute format('create trigger %I before update on public.%I for each row execute function public.prevent_tenant_change()', t||'_tenant_immutable', t);
  end loop;
end $$;

-- Controlled transition to reviewable enforces dual provenance.
create or replace function public.mark_finding_pending_review(target_finding uuid)
returns void language plpgsql security definer set search_path=public as $$
declare f public.findings;
begin
  select * into f from public.findings where id=target_finding for update;
  if f.id is null then raise exception 'finding not found'; end if;
  if not public.has_tenant_role(f.tenant_id, array['owner','admin','reviewer']::public.member_role[])
     and auth.role() <> 'service_role' then raise exception 'forbidden'; end if;
  if not exists(select 1 from public.finding_evidence e where e.finding_id=f.id and e.source_type='sop_clause')
     or not exists(select 1 from public.finding_evidence e where e.finding_id=f.id and e.source_type='interaction')
  then raise exception 'dual provenance required'; end if;
  update public.findings set status='pending_review' where id=f.id;
end $$;
revoke all on function public.mark_finding_pending_review(uuid) from public;
grant execute on function public.mark_finding_pending_review(uuid) to authenticated, service_role;

-- RLS: service_role bypasses; authenticated access is tenant-scoped.
alter table public.tenants enable row level security;
alter table public.memberships enable row level security;
alter table public.sop_documents enable row level security;
alter table public.sop_versions enable row level security;
alter table public.sop_clauses enable row level security;
alter table public.rulesets enable row level security;
alter table public.rules enable row level security;
alter table public.ingestion_sources enable row level security;
alter table public.interactions enable row level security;
alter table public.evaluation_jobs enable row level security;
alter table public.evaluation_attempts enable row level security;
alter table public.findings enable row level security;
alter table public.finding_evidence enable row level security;
alter table public.adjudications enable row level security;
alter table public.drift_snapshots enable row level security;
alter table public.notification_endpoints enable row level security;
alter table public.notification_events enable row level security;
alter table public.circuit_breakers enable row level security;
alter table public.audit_events enable row level security;

create policy tenants_select on public.tenants for select using (public.is_tenant_member(id));
create policy tenants_insert on public.tenants for insert with check (created_by=auth.uid());
create policy tenants_update on public.tenants for update using (public.has_tenant_role(id,array['owner','admin']::public.member_role[]));

create policy memberships_select on public.memberships for select using (public.is_tenant_member(tenant_id));
create policy memberships_manage on public.memberships for all
using (public.has_tenant_role(tenant_id,array['owner','admin']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin']::public.member_role[]));

-- Read policies for every tenant-bearing domain table.
create policy sop_documents_read on public.sop_documents for select using (public.is_tenant_member(tenant_id));
create policy sop_versions_read on public.sop_versions for select using (public.is_tenant_member(tenant_id));
create policy sop_clauses_read on public.sop_clauses for select using (public.is_tenant_member(tenant_id));
create policy rulesets_read on public.rulesets for select using (public.is_tenant_member(tenant_id));
create policy rules_read on public.rules for select using (public.is_tenant_member(tenant_id));
create policy ingestion_sources_read on public.ingestion_sources for select using (public.is_tenant_member(tenant_id));
create policy interactions_read on public.interactions for select using (public.is_tenant_member(tenant_id));
create policy evaluation_jobs_read on public.evaluation_jobs for select using (public.is_tenant_member(tenant_id));
create policy evaluation_attempts_read on public.evaluation_attempts for select using (public.is_tenant_member(tenant_id));
create policy findings_read on public.findings for select using (public.is_tenant_member(tenant_id));
create policy finding_evidence_read on public.finding_evidence for select using (public.is_tenant_member(tenant_id));
create policy adjudications_read on public.adjudications for select using (public.is_tenant_member(tenant_id));
create policy drift_snapshots_read on public.drift_snapshots for select using (public.is_tenant_member(tenant_id));
create policy notification_endpoints_read on public.notification_endpoints for select using (public.is_tenant_member(tenant_id));
create policy notification_events_read on public.notification_events for select using (public.is_tenant_member(tenant_id));
create policy circuit_breakers_read on public.circuit_breakers for select using (public.is_tenant_member(tenant_id));
create policy audit_events_read on public.audit_events for select using (public.has_tenant_role(tenant_id,array['owner','admin','reviewer','sop_owner']::public.member_role[]));

-- Human-authored domain writes.
create policy sop_documents_write on public.sop_documents for all
using (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]));
create policy sop_versions_write on public.sop_versions for all
using (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]));
create policy sop_clauses_write on public.sop_clauses for all
using (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]));
create policy rulesets_write on public.rulesets for all
using (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner']::public.member_role[]));
create policy rules_write on public.rules for all
using (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner','reviewer']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin','sop_owner','reviewer']::public.member_role[]));
create policy adjudications_insert on public.adjudications for insert
with check (
  decided_by=auth.uid() and
  public.has_tenant_role(tenant_id,array['owner','admin','reviewer']::public.member_role[])
);
create policy notification_endpoints_write on public.notification_endpoints for all
using (public.has_tenant_role(tenant_id,array['owner','admin']::public.member_role[]))
with check (public.has_tenant_role(tenant_id,array['owner','admin']::public.member_role[]));

-- Privilege defense in depth: app users cannot mutate worker/audit tables directly.
revoke insert, update, delete on public.interactions, public.evaluation_jobs,
  public.evaluation_attempts, public.findings, public.finding_evidence,
  public.drift_snapshots, public.notification_events, public.circuit_breakers,
  public.audit_events from anon, authenticated;

commit;
