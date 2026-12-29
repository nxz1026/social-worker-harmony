/**
 * 社工工作台鸿蒙端 v7 强类型数据模型（严格 ArkTS，禁止 any）。
 */

export interface LoginResp {
  token: string;
  username: string;
  role: string;
  client_type?: string;
  ttl_hours?: number;
}

export interface ProjectSummary {
  id: string;
  slug: string;
  name: string;
  short_name?: string;
  suite_id?: string;
  period_start?: string;
  period_end?: string;
  total_budget?: number;
  status?: string;
  unit_count?: number;
  approved_count?: number;
  red_count?: number;
  amber_count?: number;
  pending_inbox_count?: number;
}

export interface ProjectListResp {
  total?: number;
  items: ProjectSummary[];
}

export interface ProjectDetailResp {
  project: ProjectSummary;
  units: ServiceUnit[];
}

export interface ServiceUnit {
  id: string;
  project_id: string;
  unit_kind?: string;
  seq_no?: number;
  code?: string;
  title: string;
  workflow_stage?: string;
  occurred_date?: string;
  actual_count?: number;
  settled_amount?: number;
  facts_rev?: number;
}

export interface CreateUnitResp {
  unit?: ServiceUnit;
}

export interface UnitFacts {
  unit_id: string;
  facts_rev?: number;
  occurred_date?: string;
  time_range?: string;
  location?: string;
  target_audience?: string;
  leader_name?: string;
  worker_names?: string;
  expected_count?: number;
  actual_count?: number;
  volunteer_count?: number;
  questionnaire_count?: number;
  satisfaction_score?: number;
  planned_budget?: number;
  settled_amount?: number;
}

export interface UnitFactsPatch {
  occurred_date?: string;
  location?: string;
  actual_count?: number | null;
  volunteer_count?: number | null;
  questionnaire_count?: number | null;
}

export interface UnitExpense {
  id?: string;
  budget_category?: string;
  item_name: string;
  spec?: string;
  quantity?: number;
  unit_price?: number;
  amount?: number;
  merchant?: string;
  invoice_no?: string;
  invoice_date?: string;
  is_consumable?: boolean;
}

export interface AssetExtractedMeta {
  collection_key?: string;
  matched_items?: string[];
  signed_for?: string;
}

export interface AssetItem {
  id: string;
  orig_filename: string;
  media_kind: string;
  mime_type?: string;
  byte_size?: number;
  sha256?: string;
  invoice_no?: string;
  ocr_text?: string;
  created_at?: string;
  extracted_meta?: AssetExtractedMeta;
}

export interface UnitNote {
  id: string;
  source?: string;
  author?: string;
  content: string;
  created_at?: string;
}

export interface AuditFinding {
  rule_code: string;
  level: string;
  title: string;
  detail: string;
  fingerprint?: string;
  item_name?: string;
  amount?: number;
}

export interface AuditReport {
  unit_id?: string;
  red_lights: AuditFinding[];
  amber_lights: AuditFinding[];
  can_submit_review?: boolean;
}

export interface ProposedExpenseRow {
  item_name?: string;
  amount?: number;
  budget_category?: string;
  invoice_no?: string;
}

export interface ProposedBindSigned {
  deliverable_key?: string;
  asset_id?: string;
}

export interface InboxProposedAction {
  expense_row?: ProposedExpenseRow;
  bind_signed?: ProposedBindSigned;
  matched_items?: string[];
  collection_key?: string;
}

export interface InboxItem {
  id: string;
  detected_kind: string;
  confidence?: number;
  raw_text?: string;
  status?: string;
  asset_id?: string;
  proposed_action?: InboxProposedAction;
  created_at?: string;
}

export interface InboxUploadResp {
  items: InboxItem[];
  audit?: AuditReport;
}

export interface FactsPatchResp {
  facts: UnitFacts;
  changed?: boolean;
  audit?: AuditReport;
}

export interface DeleteAssetResp {
  ok: boolean;
  asset_id: string;
  audit?: AuditReport;
}

export interface UnitWorkspace {
  project: ProjectSummary;
  unit: ServiceUnit;
  facts: UnitFacts;
  notes: UnitNote[];
  expenses: UnitExpense[];
  assets: AssetItem[];
  inbox_pending: InboxItem[];
  audit?: AuditReport;
}

export interface DashboardSummary {
  project_count: number;
  unit_count: number;
  approved_count: number;
  todo_count: number;
  total_budget?: number;
  total_spent?: number;
}

export interface DashboardTodo {
  priority: string;
  kind: string;
  project_id: string;
  project_name: string;
  unit_id: string;
  title: string;
  detail: string;
}

export interface DashboardData {
  summary?: DashboardSummary;
  projects?: ProjectSummary[];
  todos?: DashboardTodo[];
  recent_units?: ServiceUnit[];
}

export interface PersonItem {
  id: number;
  name: string;
  phone_masked?: string;
  community?: string;
  address_building?: string;
  tags?: string[];
  next_follow_at?: string;
  note_summary?: string;
}

export interface ClientEvent {
  id: number;
  title: string;
  body: string;
  project?: string;
  activity?: string;
  route?: string;
  created_at?: string;
}

export interface OfflineDraft {
  id: string;
  kind: 'note' | 'photo';
  projectId: string;
  projectName: string;
  unitId: string;
  unitTitle: string;
  content: string;
  filePath: string;
  fileName: string;
  mimeType: string;
  createdAt: number;
  lastError: string;
}

export interface LogEntry {
  level: 'info' | 'warn' | 'error';
  tag: string;
  message: string;
  ts: number;
}
