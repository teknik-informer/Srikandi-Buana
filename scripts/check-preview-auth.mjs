// Read-only diagnostics for this explicitly scoped Preview. Never print credentials/errors/PII.
import {neon} from '@neondatabase/serverless';
const prefix='[preview-auth-check]';
if(process.env.VERCEL_ENV!=='preview'||process.env.VERCEL_GIT_COMMIT_REF!=='arena/63969216-srikandi-buana'){
 console.log(prefix,'SKIPPED (not the authorized Preview branch)');
}else{
 const connection=process.env.V9_DATABASE_URL?.trim()||'';
 const pepper=process.env.V9_HASH_PEPPER||'';
 const config={databasePresent:Boolean(connection),databaseUrlValid:false,pepperPresent:Boolean(pepper),pepperLengthValid:pepper.length>=32};
 try{const url=new URL(connection);config.databaseUrlValid=['postgres:','postgresql:'].includes(url.protocol)&&Boolean(url.hostname)&&Boolean(url.username)&&Boolean(url.pathname.replace('/',''));}catch{/* format only */}
 console.log(prefix,'CONFIG',JSON.stringify(config));
 if(config.databaseUrlValid&&config.pepperLengthValid){
  try{
   const sql=neon(connection);
   const tables=['user_accounts','login_rate_limits','role_assignments','organizations','field_applications','sessions'];
   const requiredColumns={user_accounts:['id','password_hash','status','email_verified_at','legacy_auth_eligible','updated_at','last_login_at','password_changed_at'],login_rate_limits:['subject_hash','ip_hash','locked_until','attempt_count','window_started_at','updated_at'],role_assignments:['user_id','role_key','organization_id','scope_unit_id','is_active','valid_from','valid_until','created_at'],sessions:['token_hash','user_id','expires_at']};
   const rows=await sql`SELECT table_name,column_name FROM information_schema.columns WHERE table_schema='v9' AND table_name=ANY(${tables}::text[])`;
   const missingColumns=Object.entries(requiredColumns).flatMap(([table,columns])=>columns.filter(column=>!rows.some(r=>r.table_name===table&&r.column_name===column)).map(column=>table+'.'+column));
   const permissions=await sql`SELECT c.relname AS table_name,has_table_privilege(current_user,c.oid,'SELECT') AS can_select,has_table_privilege(current_user,c.oid,'INSERT') AS can_insert,has_table_privilege(current_user,c.oid,'UPDATE') AS can_update,has_table_privilege(current_user,c.oid,'DELETE') AS can_delete,c.relrowsecurity AS rls FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='v9' AND c.relname=ANY(${tables}::text[])`;
   console.log(prefix,'DATABASE',JSON.stringify({connected:true,missingTables:tables.filter(t=>!permissions.some(r=>r.table_name===t)),missingColumns,permissions}));
  }catch(error){
   const code=typeof error?.code==='string'&&/^[A-Z0-9]{5}$/.test(error.code)?error.code:'UNAVAILABLE';
   console.log(prefix,'DATABASE',JSON.stringify({connected:false,code}));
  }
 }
}
