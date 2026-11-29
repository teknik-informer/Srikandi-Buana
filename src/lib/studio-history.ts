import 'server-only';
import {requireRoles} from '@/lib/session';
import {getV9Sql,rowsFromResult} from '@/lib/db';
import {CONFIG_HISTORY_KINDS,parseHistoryFilter,type HistoryFilter} from '@/lib/studio-history-schema';
export interface ConfigHistoryEvent {id:string;action:string;actor_ref:string|null;occurred_at:string;display_time:string}
export interface ConfigHistoryResult {events:ConfigHistoryEvent[];filter:HistoryFilter;nextCursor:string|null;error?:string;unavailable:boolean}
export async function getStudioConfigHistory(params:Record<string,string|string[]|undefined>):Promise<ConfigHistoryResult>{
 const identity=await requireRoles(['platform_admin','organization_admin']);
 const parsed=parseHistoryFilter(params),filter=parsed.filter;
 const empty={events:[],filter,nextCursor:null,unavailable:false};
 if(parsed.error)return {...empty,error:parsed.error};
 const allowed=CONFIG_HISTORY_KINDS.filter(item=>filter.kind==='all'||item.key===filter.kind).map(item=>({action:item.action,entity:item.entity}));
 try{
  const sql=getV9Sql();
  const result=await sql`
   SELECT audit.id::text,audit.action,
    right(audit.actor_user_id::text,8) AS actor_ref,
    to_char(audit.occurred_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS occurred_at,
    to_char(audit.occurred_at AT TIME ZONE 'Asia/Jakarta','DD Mon YYYY, HH24:MI:SS') AS display_time
   FROM v9.audit_events AS audit
   WHERE audit.organization_id=${identity.organizationId}
    AND audit.entity_type='system_setting'
    AND (audit.action,audit.entity_id) IN (SELECT entry->>'action',entry->>'entity' FROM jsonb_array_elements(${JSON.stringify(allowed)}::jsonb) AS entry)
    AND (${filter.from||null}::date IS NULL OR audit.occurred_at>=(${filter.from||null}::date::timestamp AT TIME ZONE 'Asia/Jakarta'))
    AND (${filter.to||null}::date IS NULL OR audit.occurred_at<((${filter.to||null}::date+1)::timestamp AT TIME ZONE 'Asia/Jakarta'))
    AND (${filter.cursorTime}::timestamptz IS NULL OR (audit.occurred_at,audit.id)<(${filter.cursorTime}::timestamptz,${filter.cursorId}::uuid))
   ORDER BY audit.occurred_at DESC,audit.id DESC LIMIT 26
  `;
  const rows=rowsFromResult<ConfigHistoryEvent>(result),events=rows.slice(0,25),last=events.at(-1);
  return {events,filter,nextCursor:rows.length>25&&last?last.occurred_at+'|'+last.id:null,unavailable:false};
 }catch{
  console.warn('[studio-history] Configuration history unavailable');
  return {...empty,unavailable:true};
 }
}
