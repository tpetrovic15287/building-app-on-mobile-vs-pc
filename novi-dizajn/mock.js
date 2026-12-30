'use strict';
// Stands in for the real database: the same calls and the same answers as the live site,
// with made-up people, saved only in this browser.
const sb=(()=>{
const KEY='klub-demo-2',ago=n=>{const d=new Date;d.setDate(d.getDate()-n);return d},iso=d=>`${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,'0')}-${String(d.getDate()).padStart(2,'0')}`;
const seed=()=>({n:100,club:'Stolnoteniski klub Topspin',venue:'Gradska sportska dvorana, dvorana 2',contact:'klub@example.com',open:true,
people:[['u1','Leo Marić','member',1],['u2','Mina Kovačević','editor',1],['u3','Tomislav Babić','admin',1],['u4','Petra Novak','member',1],['u5','Jakov Horvat','member',0],['u6','Sara Jurić','member',1],['u7','Ivan Perić','member',0],['u8','Lucija Šimić','member',1]].map(([id,name,role,paid])=>({id,name,role,paid:!!paid})).concat([{id:'r1',name:'Elena Vuković',email:'elena@example.com',level:'Početnik',role:'pending'},{id:'r2',name:'Bruno Knežević',email:'bruno@example.com',level:'Ligaški igrač',role:'pending'}]),
sess:[{id:'s1',day:2,time:'18:30',name:'Trening za početnike',cap:12,b:['u7','u5','u8']},{id:'s2',day:4,time:'19:00',name:'Klupska večer',cap:16,b:['u2','u4','u5','u6','u8','u7']},{id:'s3',day:6,time:'10:00',name:'Vježbe s više loptica',cap:4,b:['u2','u4','u6']}],
teams:[['t1','Topspin A',1],['t2','Topspin B',1],['t3','STK Luka',0],['t4','STK Sjever',0],['t5','STK Mlin',0]].map(([id,name,own])=>({id,name,own:!!own})),
match:[['t1','t3',6,4,30],['t4','t2',5,5,29],['t5','t1',3,7,23],['t2','t3',4,6,22],['t4','t5',8,2,16],['t1','t2',5,5,15],['t3','t4',6,4,9],['t2','t5',7,3,8],['t4','t1',4,6,2]].map(([h,a,hs,as,n],i)=>({id:'g'+i,h,a,hs,as,d:iso(ago(n))})),
ladder:['u6','u4','u2','u1','u8','u5','u7'],res:[['u6','u4','3–2'],['u2','u1','3–1'],['u8','u5','3–0']],
posts:[{id:'p1',t:'Otvorena večer za nove igrače',x:'Dođite na besplatan probni trening. Rekete možete posuditi kod nas, a trener će vam pomoći s prvim udarcima.',pub:true,mem:false,by:'u2',at:+ago(2)},{id:'p2',t:'Turnir parova: pronađite partnera',x:'Parove slažemo prema klupskoj ljestvici da svaki meč bude izjednačen. Ako trebate partnera, javite se Tomislavu na klupskoj večeri.',pub:true,mem:true,by:'u3',at:+ago(6)},{id:'p3',t:'Stigli su novi stolovi',x:'Fotografije objavljujemo čim ih postavimo u dvorani 2.',pub:false,mem:false,by:'u2',at:+ago(1)}]});
let M={d:seed(),me:'u1'};try{const s=JSON.parse(localStorage.getItem(KEY));if(s?.d)M=s}catch{}
const save=()=>{try{localStorage.setItem(KEY,JSON.stringify(M))}catch{}},P=id=>M.d.people.find(p=>p.id===id),nm=id=>P(id)?.name||'Bivši član',lvl=()=>Math.max(0,['pending','member','editor','admin'].indexOf(P(M.me)?.role));
const no=m=>{throw{code:'P0001',message:m}},need=n=>lvl()<n&&no('Nemate ovlasti za ovu radnju.');
const next=s=>{const n=new Date,d=new Date(n),[h,m]=s.time.split(':');d.setDate(d.getDate()+(s.day-d.getDay()+7)%7);d.setHours(h,m,0,0);if(d<=n)d.setDate(d.getDate()+7);return iso(d)};
const drop=(a,f)=>{const i=a.findIndex(f);if(i>=0)a.splice(i,1)},put=(k,id,o,x={})=>{const a=M.d[k],i=a.find(y=>y.id===id);i?Object.assign(i,o):a.push({id:k+M.d.n++,...x,...o})};
const stop=id=>{drop(M.d.ladder,x=>x===id);M.d.sess.forEach(s=>drop(s.b,x=>x===id))},fixed=id=>['u1','u2','u3'].includes(id)&&no('Ovu osobu demo koristi za prikaz uloga.');
const R={
club_data(){const d=M.d,l=lvl(),m=P(M.me),r={club:d.club,venue:d.venue,contact:d.contact,open:d.open,me:m?{id:m.id,name:m.name,role:m.role,paid:!!m.paid}:null,
posts:d.posts.filter(p=>p.pub||l>1).sort((a,b)=>b.at-a.at).map(p=>({...p,x:p.mem&&l<1?null:p.x,by:l?nm(p.by):null})),
sess:[...d.sess].sort((a,b)=>(a.day+6)%7-(b.day+6)%7||a.time.localeCompare(b.time)).map(({b,...s})=>({...s,date:next(s),taken:b.length,mine:b.includes(M.me),names:l?b.map(nm):null})),teams:d.teams,match:[...d.match].sort((a,b)=>b.d.localeCompare(a.d))};
if(l)Object.assign(r,{people:d.people.filter(p=>p.role!=='pending').sort((a,b)=>a.name.localeCompare(b.name,'hr')),ladder:d.ladder,res:d.res.slice(0,8).map(([w,x,s])=>({w:nm(w),l:nm(x),s}))});
if(l>2)r.req=d.people.filter(p=>p.role==='pending');return JSON.parse(JSON.stringify(r))},
save_post(a){need(2);put('posts',a.p_id,{t:a.p_title,x:a.p_body,pub:a.p_published,mem:a.p_members_only},{by:M.me,at:Date.now()})},
save_session(a){need(2);const s=M.d.sess.find(s=>s.id===a.p_id),mv=s&&(s.day!==a.p_day||s.time!==a.p_time);if(s&&!mv&&a.p_cap<s.b.length)no('Već je prijavljeno više članova od tog broja mjesta.');put('sess',a.p_id,{day:a.p_day,time:a.p_time,name:a.p_name,cap:a.p_cap,...(mv?{b:[]}:{})},{b:[]})},
save_team(a){need(2);put('teams',a.p_id,{name:a.p_name,own:a.p_own})},
save_match(a){need(2);put('match',a.p_id,{h:a.p_home,a:a.p_away,hs:a.p_home_score,as:a.p_away_score,d:a.p_played})},
delete_item(a){need(2);const k={post:'posts',sess:'sess',team:'teams',match:'match'}[a.p_kind];drop(M.d[k],x=>x.id===a.p_id);if(k==='teams')M.d.match=M.d.match.filter(m=>m.h!==a.p_id&&m.a!==a.p_id)},
book(a){need(1);if(lvl()>2)no('Administratorski račun ne može rezervirati mjesto.');const s=M.d.sess.find(s=>s.id===a.p_session);drop(s.b,x=>x===M.me);if(a.p_on){if(s.b.length>=s.cap)no('Termin je popunjen.');s.b.push(M.me)}},
report_result(a){need(1);const l=M.d.ladder,w=a.p_won?M.me:a.p_opponent,x=a.p_won?a.p_opponent:M.me,i=l.indexOf(w),j=l.indexOf(x);if(i<0||j<0||i===j)no('Odaberite protivnika s ljestvice.');if(i>j){l.splice(i,1);l.splice(j,0,w)}M.d.res.unshift([w,x,a.p_sets])},
set_role(a){need(3);fixed(a.p_user);P(a.p_user).role=a.p_role;if(a.p_role==='admin')stop(a.p_user);else if(!M.d.ladder.includes(a.p_user))M.d.ladder.push(a.p_user)},
set_paid(a){need(3);P(a.p_user).paid=a.p_paid},
remove_account(a){fixed(a.p_user);if(a.p_user!==M.me)need(3);stop(a.p_user);drop(M.d.people,p=>p.id===a.p_user)},
save_club(a){need(3);Object.assign(M.d,{club:a.p_name,venue:a.p_venue,contact:a.p_contact,open:a.p_open})}};
const go=f=>{try{const data=f();save();return Promise.resolve({data,error:null})}catch(error){return Promise.resolve({data:null,error})}};
return{demo:{role:()=>({u1:'member',u2:'editor',u3:'admin'})[M.me]||(M.me?'':'guest'),as(r){M.me={member:'u1',editor:'u2',admin:'u3'}[r]||null;save()},reset(){M={d:seed(),me:M.me&&['u1','u2','u3'].includes(M.me)?M.me:null};save()}},
rpc:(f,a={})=>go(()=>R[f](a)),
auth:{onAuthStateChange(){},getSession:()=>Promise.resolve({data:{session:M.me?{}:null}}),signOut:()=>go(()=>{M.me=null}),
signUp:o=>go(()=>{const id='n'+M.d.n++;M.d.people.push({id,name:o.options.data.name,level:o.options.data.level,email:o.email,role:'pending'});M.me=id}),
signInWithPassword:()=>go(()=>{M.me='u1'}),resetPasswordForEmail:()=>go(()=>no('Demo ne šalje e-poštu.')),updateUser:()=>go(()=>no('Demo nema prave lozinke.'))}};
})();
