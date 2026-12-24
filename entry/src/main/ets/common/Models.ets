/**
 * 社工工作台鸿蒙端强类型数据模型（严格 ArkTS，禁止 any）。
 */

export interface LoginResp {
  token: string;
  username: string;
  role: string;
  client_type?: string;
  ttl_hours?: number;
}

export interface ProjectItem {
  name: string;
  short_name?: string;
  title?: string;
  access?: string;
}

export interface ActivityItem {
  dir: string;
  dirname?: string;
  name?: string;
  code?: string;
  status?: string;
  missing_count?: number;
}

export interface CopilotActionCard {
  id?: string;
  action_id?: string;
  kind?: string;
  title?: string;
  summary?: string;
  status?: string;
  path?: string;
}

export interface CopilotMessage {
  id: string;
  role: 'user' | 'assistant';
  content: string;
  cards: CopilotActionCard[];
  createdAt: number;
}

export interface CopilotChatResp {
  session_id: string;
  reply: string;
  cards?: CopilotActionCard[];
  active_project?: string;
  active_activity?: string;
}

export interface CopilotSuggestion {
  label: string;
  prompt: string;
}

export interface PersonItem {
  id: number;
  name: string;
  phone_masked?: string;
  community?: string;
  tags?: string[];
  next_follow_at?: string;
  note_summary?: string;
}

export interface DashboardTodo {
  title: string;
  detail?: string;
  project?: string;
  activity?: string;
  level?: string;
}

export interface DashboardData {
  total_projects?: number;
  total_activities?: number;
  todos?: DashboardTodo[];
  warnings?: DashboardTodo[];
  recent?: ActivityItem[];
}

export interface ClientEvent {
  id: number;
  title: string;
  body: string;
  project?: string;
  activity?: string;
  created_at?: string;
}

export interface OfflineDraft {
  id: string;
  kind: 'note' | 'photo';
  project: string;
  activity: string;
  content: string;
  filePath: string;
  fileName: string;
  shotDate: string;
  createdAt: number;
  lastError: string;
}

export interface LogEntry {
  level: 'info' | 'warn' | 'error';
  tag: string;
  message: string;
  ts: number;
}
