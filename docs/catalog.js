'use strict';
window.GeoCatalog=Object.freeze({
 sectors:Object.freeze(['Water and Sanitation','Waste Management','Infrastructure and Housing','Land & Tenure Security','Agriculture','Livelihoods','Climate Change']),
 assets:Object.freeze(['Water point','Toilet','Sanitation facility','Farm','Garden','Green house','Land','House','Multi-purpose facility','Market','Drainage','Dump site','Other']),
 isOther:s=>String(s??'').trim().toLowerCase()==='other',
 withOther:types=>{const list=[...new Set(types||[])];if(!list.some(x=>String(x).trim().toLowerCase()==='dump site')){const i=list.findIndex(x=>String(x).trim().toLowerCase()==='other');if(i<0)list.push('Dump site');else list.splice(i,0,'Dump site')}return list.some(x=>String(x).trim().toLowerCase()==='other')?list:[...list,'Other']},
 otherValue:(type,value)=>String(type??'').trim().toLowerCase()==='other'?String(value??'').trim().slice(0,150):'',
 label:s=>({'Housing':'Infrastructure and Housing','Water and sanitation':'Water and Sanitation','Climate change':'Climate Change','Solid waste management':'Waste Management','Land governance':'Land & Tenure Security'}[s]||s||'Unclassified')
});
