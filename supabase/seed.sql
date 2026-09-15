-- Realistic, repeatable refund-operations demo.
-- Fixed UUIDs let UI fixtures and E2E tests reference stable records.
begin;

insert into public.tenants (
  id,name,slug,agent_masking_enabled,retention_days,redaction_policy_version,
  drift_window_days,drift_observation_cap,minimum_drift_observations,
  alert_precision_threshold,warning_tolerance,critical_tolerance
) values (
  '10000000-0000-4000-8000-000000000001',
  'Northstar Support','northstar-demo',true,365,'pii-v1',90,100,20,0.9500,0.1000,0.2000
) on conflict (id) do nothing;

insert into public.sop_documents (
  id,tenant_id,title,description,source_kind,source_external_id
) values (
  '20000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  'Customer Refunds and Exceptions',
  'Approved handling rules for standard refunds, supervisor approval, and evidence capture.',
  'manual','refund-policy'
) on conflict (id) do nothing;

insert into public.sop_versions (
  id,tenant_id,sop_document_id,version_number,status,source_uri,
  normalized_sha256,effective_from,approved_at
) values (
  '21000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '20000000-0000-4000-8000-000000000001',
  3,'active','demo://refund-policy/v3',
  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  now()-interval '120 days',now()-interval '125 days'
) on conflict (id) do nothing;

update public.sop_documents
set active_version_id='21000000-0000-4000-8000-000000000001'
where id='20000000-0000-4000-8000-000000000001'
  and active_version_id is distinct from '21000000-0000-4000-8000-000000000001';

insert into public.sop_clauses (
  id,tenant_id,sop_version_id,ordinal,stable_key,heading,body,locator,body_sha256
) values
(
  '22000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  1,'refund-window','Standard refund window',
  'Agents may issue a refund without supervisor approval when the request is made within 30 calendar days of purchase and the refund is no more than $100.',
  '{"page":2,"section":"2.1"}',
  '1111111111111111111111111111111111111111111111111111111111111111'
),
(
  '22000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  2,'supervisor-approval','Supervisor approval',
  'Refunds above $100, or requests made more than 30 calendar days after purchase, require documented supervisor approval before the refund is issued.',
  '{"page":2,"section":"2.2"}',
  '2222222222222222222222222222222222222222222222222222222222222222'
),
(
  '22000000-0000-4000-8000-000000000003',
  '10000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  3,'case-note','Required case note',
  'The case note must record the refund amount, purchase date, reason, approval reference when required, and customer notification.',
  '{"page":3,"section":"2.4"}',
  '3333333333333333333333333333333333333333333333333333333333333333'
) on conflict (id) do nothing;

insert into public.rulesets (
  id,tenant_id,sop_document_id,sop_version_id,version_number,name,status,
  evaluator_version,activated_at
) values (
  '30000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '20000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  3,'Refund Controls v3','active','deterministic-1.0.0',now()-interval '120 days'
) on conflict (id) do nothing;

insert into public.rules (
  id,tenant_id,ruleset_id,sop_clause_id,stable_key,title,description,tier,status,
  rule_kind,definition,severity,calibrated_sample_size,calibrated_true_positives,alert_enabled
) values
(
  '31000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  '22000000-0000-4000-8000-000000000002',
  'approval-over-100','Approval required above $100',
  'Flags an issued refund above $100 when no supervisor approval reference is present.',
  'tier_1_deterministic','active','threshold',
  '{"all":[{"fact":"refund_issued","op":"eq","value":true},{"fact":"refund_amount_usd","op":"gt","value":100},{"fact":"supervisor_approval_ref","op":"missing"}]}',
  'high',40,39,true
),
(
  '31000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  '22000000-0000-4000-8000-000000000003',
  'complete-case-note','Required refund evidence',
  'Requires the standard structured evidence in the case note.',
  'tier_1_deterministic','active','evidence_presence',
  '{"required":["refund_amount_usd","purchase_date","refund_reason","customer_notified"]}',
  'medium',60,58,true
) on conflict (id) do nothing;

insert into public.ingestion_sources (
  id,tenant_id,source_kind,display_name,status,config_public
) values (
  '40000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  'zendesk','Zendesk — North America','active',
  '{"workspace":"northstar-demo","sync":"hourly","content_mode":"redacted"}'
) on conflict (id) do nothing;

insert into public.interactions (
  id,tenant_id,ingestion_source_id,external_id,source_kind,channel,occurred_at,
  subject_mask,redacted_content,structured_facts,source_metadata,content_sha256,
  redaction_version,redacted_at
) values
(
  '41000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '40000000-0000-4000-8000-000000000001',
  'ZD-48291','zendesk','email',now()-interval '2 hours',
  'Agent N-184',
  'Customer requested a $149.00 refund 18 days after purchase. Agent issued the refund. Case note says: customer unhappy; refund completed; confirmation sent. No supervisor approval reference was recorded.',
  '{"refund_issued":true,"refund_amount_usd":149,"days_since_purchase":18,"purchase_date":"2026-08-27","refund_reason":"customer dissatisfied","customer_notified":true,"supervisor_approval_ref":null}',
  '{"ticket_id":"48291","queue":"Billing","region":"NA"}',
  'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
  'pii-v1',now()-interval '2 hours'
),
(
  '41000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '40000000-0000-4000-8000-000000000001',
  'ZD-48276','zendesk','chat',now()-interval '6 hours',
  'Agent N-052',
  'Customer requested an $84.50 refund 12 days after purchase. Agent verified the order, recorded the reason, issued the refund, and sent confirmation.',
  '{"refund_issued":true,"refund_amount_usd":84.5,"days_since_purchase":12,"purchase_date":"2026-09-02","refund_reason":"duplicate order","customer_notified":true}',
  '{"ticket_id":"48276","queue":"Billing","region":"NA"}',
  'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc',
  'pii-v1',now()-interval '6 hours'
),
(
  '41000000-0000-4000-8000-000000000003',
  '10000000-0000-4000-8000-000000000001',
  '40000000-0000-4000-8000-000000000001',
  'ZD-48103','zendesk','email',now()-interval '2 days',
  'Agent N-207',
  'Customer asked for a refund after a replacement shipment failed. The source order date was not available in the imported ticket and no refund transaction appeared in the connector payload.',
  '{"refund_issued":null,"refund_amount_usd":null,"days_since_purchase":null,"supervisor_approval_ref":null}',
  '{"ticket_id":"48103","queue":"Escalations","region":"NA","connector_partial":true}',
  'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
  'pii-v1',now()-interval '2 days'
) on conflict (id) do nothing;

insert into public.evaluation_jobs (
  id,tenant_id,interaction_id,sop_version_id,ruleset_id,status,idempotency_key,
  evaluator_version,redaction_version,prompt_version,model_version,attempt_count,
  completed_at,result_summary
) values
(
  '50000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '41000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  'succeeded','eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee',
  'deterministic-1.0.0','pii-v1','none','none',1,now()-interval '119 minutes',
  '{"rules_evaluated":2,"findings_created":1}'
),
(
  '50000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '41000000-0000-4000-8000-000000000003',
  '21000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  'succeeded','ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff',
  'deterministic-1.0.0','pii-v1','none','none',1,now()-interval '47 hours',
  '{"rules_evaluated":2,"findings_created":1}'
) on conflict (id) do nothing;

insert into public.findings (
  id,tenant_id,evaluation_job_id,interaction_id,sop_version_id,ruleset_id,rule_id,
  classification,evidence_tier,status,severity,title,summary,evidence_quality,
  is_unconfirmed,evaluator_version,redaction_version,prompt_version,model_version,detected_at
) values
(
  '60000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '50000000-0000-4000-8000-000000000001',
  '41000000-0000-4000-8000-000000000001',
  '21000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  '31000000-0000-4000-8000-000000000001',
  'behavior_deviation','tier_1_deterministic','pending_review','high',
  'Refund above $100 lacks approval',
  'A $149 refund was issued without a recorded supervisor approval reference.',
  1.0000,false,'deterministic-1.0.0','pii-v1','none','none',now()-interval '119 minutes'
),
(
  '60000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '50000000-0000-4000-8000-000000000002',
  '41000000-0000-4000-8000-000000000003',
  '21000000-0000-4000-8000-000000000001',
  '30000000-0000-4000-8000-000000000001',
  '31000000-0000-4000-8000-000000000002',
  'insufficient_evidence','tier_1_deterministic','pending_review','low',
  'Source payload is incomplete',
  'The interaction does not establish whether a refund occurred or whether required evidence existed.',
  0.2500,true,'deterministic-1.0.0','pii-v1','none','none',now()-interval '47 hours'
) on conflict (id) do nothing;

insert into public.finding_evidence (
  id,tenant_id,finding_id,source_type,sop_clause_id,interaction_id,start_offset,end_offset,excerpt,locator
) values
(
  '61000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '60000000-0000-4000-8000-000000000001',
  'sop_clause','22000000-0000-4000-8000-000000000002',null,0,149,
  'Refunds above $100, or requests made more than 30 calendar days after purchase, require documented supervisor approval before the refund is issued.',
  '{"page":2,"section":"2.2"}'
),
(
  '61000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  '60000000-0000-4000-8000-000000000001',
  'interaction',null,'41000000-0000-4000-8000-000000000001',19,177,
  '$149.00 refund 18 days after purchase. Agent issued the refund. Case note says: customer unhappy; refund completed; confirmation sent. No supervisor approval reference',
  '{"message":1,"field":"redacted_content"}'
),
(
  '61000000-0000-4000-8000-000000000003',
  '10000000-0000-4000-8000-000000000001',
  '60000000-0000-4000-8000-000000000002',
  'sop_clause','22000000-0000-4000-8000-000000000003',null,0,146,
  'The case note must record the refund amount, purchase date, reason, approval reference when required, and customer notification.',
  '{"page":3,"section":"2.4"}'
),
(
  '61000000-0000-4000-8000-000000000004',
  '10000000-0000-4000-8000-000000000001',
  '60000000-0000-4000-8000-000000000002',
  'interaction',null,'41000000-0000-4000-8000-000000000003',0,183,
  'Customer asked for a refund after a replacement shipment failed. The source order date was not available in the imported ticket and no refund transaction appeared in the connector payload.',
  '{"message":1,"field":"redacted_content","partial":true}'
) on conflict (id) do nothing;

insert into public.drift_snapshots (
  id,tenant_id,rule_id,segment_key,window_ends_at,window_days,observation_cap,
  eligible_n,deviation_x,interval_low,interval_high,label
) values (
  '70000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  '31000000-0000-4000-8000-000000000001',
  'queue:Billing',date_trunc('hour',now()),90,100,42,7,0.0801,0.3004,'medium'
) on conflict (tenant_id,rule_id,segment_key,window_ends_at) do nothing;

insert into public.notification_endpoints (
  id,tenant_id,kind,display_name,destination_masked,minimum_severity,enabled
) values (
  '80000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  'slack','#refund-qa','Slack channel ••••-qa','high',true
) on conflict (id) do nothing;

insert into public.audit_events (
  id,tenant_id,actor_kind,request_id,action,entity_type,entity_id,reason,after_safe,metadata_safe
) values
(
  '90000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  'system','seed-refund-v1','sop.version.activated','sop_version',
  '21000000-0000-4000-8000-000000000001','Demo policy activated',
  '{"version":3,"status":"active"}','{"seed":true}'
),
(
  '90000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001',
  'service','seed-refund-v1','finding.created','finding',
  '60000000-0000-4000-8000-000000000001','Deterministic rule evaluation',
  '{"classification":"behavior_deviation","severity":"high","status":"pending_review"}',
  '{"seed":true,"evaluator_version":"deterministic-1.0.0","redaction_version":"pii-v1"}'
) on conflict (id) do nothing;

commit;
