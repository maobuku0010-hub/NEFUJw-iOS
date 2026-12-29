import Foundation

/// 注入教务页面执行的只读解析脚本，依据页面自身 DOM 提取数据。
/// 页面改版时优先检查这里的选择器。
enum Scripts {

    // MARK: - 登录

    /// 三态登录检测：仅具备主页框架特征且无登录表单才算已登录。
    static let loginCheck = #"""
    (function(){
      var title=document.title||'';
      var loginForm=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'));
      var titleLogin=title.indexOf('登录')>=0;
      var person=document.getElementById('person')!=null;
      var mainFrame=document.querySelector('#searchFrom')!=null||document.querySelector('[name=frame_main]')!=null;
      var ok=!loginForm && !titleLogin && (person || mainFrame || (title.indexOf('教务')>=0 && title.indexOf('登录')<0));
      var term='';
      if(ok){
        var text=(document.body?document.body.textContent:'')+' '+title;
        text=text.replace(/\s+/g,' ');
        var m=text.match(/(20\d{2})\s*[-—_/]\s*(20\d{2})\s*学?年?\s*第?\s*([123])\s*学?期?/) ||
              text.match(/(20\d{2})\s*[-—_/]\s*(20\d{2})\s*[-—_/]\s*([123])(?!\d)/) ||
              text.match(/(20\d{2})\s*[-—_/]\s*(20\d{2})\s*学?年?/);
        if(m) term=m[1]+'-'+m[2]+(m[3]?'-'+m[3]:'');
      }
      return JSON.stringify({ok:ok,title:title,term:term});
    })()
    """#

    static let loginFormReady = #"""
    (function(){
      var acc=document.getElementById('userAccount');
      var pwd=document.getElementById('userPassword');
      var submitOk=(typeof window.submitForm1==='function')||!!document.getElementById('dl');
      return JSON.stringify({ready:!!(acc&&pwd&&submitOk)});
    })()
    """#

    /// 自动登录过程中判断是否已进入主页。
    static let alreadyLoggedIn = #"""
    (function(){
      var loginForm=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'));
      var person=document.getElementById('person')!=null;
      var mainFrame=document.querySelector('#searchFrom')!=null||document.querySelector('[name=frame_main]')!=null;
      return JSON.stringify({ok:!loginForm&&(person||mainFrame)});
    })()
    """#

    static func loginSubmit(account: String, password: String) -> String {
        #"""
        (function(u,p){
          var acc=document.getElementById('userAccount');
          var pwd=document.getElementById('userPassword');
          if(!acc||!pwd) return JSON.stringify({ok:false,msg:'登录页尚未准备好'});
          function setVal(el,v){
            el.value=v;
            try{el.dispatchEvent(new Event('input',{bubbles:true}));}catch(e){}
            try{el.dispatchEvent(new Event('change',{bubbles:true}));}catch(e){}
          }
          setVal(acc,u); setVal(pwd,p);
          if(typeof window.submitForm1==='function'){ window.submitForm1(); return JSON.stringify({ok:true}); }
          var dl=document.getElementById('dl');
          if(dl){ dl.click(); return JSON.stringify({ok:true}); }
          return JSON.stringify({ok:false,msg:'未找到登录入口'});
        })(__ACCOUNT__,__PASSWORD__)
        """#
            .replacingOccurrences(of: "__ACCOUNT__", with: jsonString(account))
            .replacingOccurrences(of: "__PASSWORD__", with: jsonString(password))
    }

    /// 从主页文本“第N周”提取当前周，作为日期锚点。
    static let week = #"""
    (function(){
      var m=(document.body?document.body.textContent:'').match(/第\s*(\d+)\s*周/);
      return JSON.stringify({week: m?parseInt(m[1],10):0, title: document.title||''});
    })()
    """#

    // MARK: - 课表

    static let timetable = #"""
    (function(){
      function opts(sel){
        var el=document.querySelector(sel);
        if(!el) return [];
        var out=[];
        for(var i=0;i<el.options.length;i++){
          var o=el.options[i];
          out.push({v:o.value,t:(o.textContent||'').trim()});
        }
        return out;
      }
      var slots=[],slotSections=[],courses=[];
      function weekRanges(time){
        var out=[];
        var body=time.replace(/\[[^\]]*\]/g,'');
        var zh=body.match(/([0-9,\-~、，\s]+)周/);
        if(zh){
          var parts=zh[1].split(/[,，、]/);
          for(var i=0;i<parts.length;i++){
            var p=parts[i].replace(/\s+/g,'');
            if(!p) continue;
            var r=p.match(/(\d+)\s*[-~]\s*(\d+)/);
            if(r){
              var a=parseInt(r[1],10), b=parseInt(r[2],10);
              if(b<a){ var t=a; a=b; b=t; }
              out.push({ws:a,we:b});
            }else{
              var s=p.match(/(\d+)/);
              if(s){ var v=parseInt(s[1],10); out.push({ws:v,we:v}); }
            }
          }
        }
        if(!out.length) out.push({ws:0,we:0});
        return out;
      }
      var table=document.querySelector('table.qz-weeklyTable');
      if(table){
        var rows=table.rows;
        var occupied={};
        for(var r=1;r<rows.length;r++){
          var cells=rows[r].cells;
          if(!cells||cells.length<2) continue;
          var axis=cells[0];
          var tEl=axis.querySelector('.index-title');
          var dEl=axis.querySelector('.index-detailtext');
          var slotName=(tEl?tEl.textContent:(axis.textContent||'')).replace(/\s+/g,' ').trim();
          var slotDetail=(dEl?dEl.textContent:'').replace(/\s+/g,' ').trim();
          slots.push(slotName);
          slotSections.push(slotDetail);
          var slotIdx=slots.length-1;
          var col=0;
          for(var c=0;c<cells.length;c++){
            while((occupied[col]||0)>0) col++;
            var cs=cells[c].colSpan||1;
            var rs=cells[c].rowSpan||1;
            var day=col;
            if(rs>1){ for(var q=0;q<cs;q++) occupied[col+q]=rs; }
            col+=cs;
            if(c===0||day<1||day>7) continue;
            var ul=cells[c].querySelector('ul[name=kbdataUl]');
            if(!ul) continue;
            var items=ul.querySelectorAll('li.courselists-item');
            for(var k=0;k<items.length;k++){
              var li=items[k];
              var nameEl=li.querySelector('.qz-hasCourse-title');
              var abbrEl=li.querySelector('.qz-hasCourse-abbrinfo');
              var codeEl=li.querySelector('span[name=kchSpan]');
              var fullEl=li.querySelector('.qz-hasCourse-fullinfo');
              var name=nameEl?nameEl.textContent.trim():'';
              var abbr=abbrEl?abbrEl.textContent.trim():'';
              var code=codeEl?codeEl.textContent.replace('课程编号','').replace(/[;：:]/g,'').trim():'';
              var full=fullEl?fullEl.textContent.trim():'';
              var time=(abbr.match(/时间[:：]([^;；]*)/)||['',''])[1].trim();
              var teacher=(abbr.match(/老师[:：]([^;；]*)/)||['',''])[1].trim();
              var room=(abbr.match(/地点[:：]([^;；]*)/)||['',''])[1].trim();
              var ss=0,se=0;
              var sm=time.match(/\[(\d+)\s*[-~]\s*(\d+)\s*节\]/);
              if(sm){ ss=parseInt(sm[1],10); se=parseInt(sm[2],10); }
              else{
                var s1=time.match(/\[(\d+)\s*节\]/);
                if(s1){ ss=parseInt(s1[1],10); se=ss; }
              }
              var wr=weekRanges(time);
              if(name){
                for(var wi=0;wi<wr.length;wi++){
                  courses.push({name:name,slot:slotIdx,day:day,weeksText:time,weekStart:wr[wi].ws,weekEnd:wr[wi].we,sectionStart:ss,sectionEnd:se,teacher:teacher,room:room,code:code,extra:full});
                }
              }
            }
          }
          var nextOccupied={};
          for(var key in occupied){ if((occupied[key]-1)>0) nextOccupied[key]=occupied[key]-1; }
          occupied=nextOccupied;
        }
      }
      var xq=document.querySelector('#xnxq01id');
      var zc=document.querySelector('#zc');
      var kbj=document.querySelector('#kbjcmsid');
      var ex='';
      try{
        var sf=document.querySelector('#searchFrom');
        if(sf && sf.baseUrl){
          ex='/jsxsd/xskb/xskb_print.do?viweType=0&showallprint=1&showkchprint=0&showkink=0&showfzmprint=0'
            +'&baseUrl='+encodeURIComponent(sf.baseUrl.value)
            +'&xsflMapListJsonStr='+encodeURIComponent(sf.xsflMapListJsonStr.value)
            +'&xnxq01id='+encodeURIComponent(sf.xnxq01id.value)
            +'&zc='+encodeURIComponent(sf.zc.value)
            +'&kbjcmsid='+encodeURIComponent(sf.kbjcmsid.value);
        }
      }catch(e){}
      return JSON.stringify({
        isLogin:(document.title||'').indexOf('登录')>=0 || !document.querySelector('#searchFrom'),
        terms:opts('#xnxq01id'),
        selectedTerm:xq?xq.value:'',
        campuses:opts('#kbjcmsid'),
        selectedCampus:kbj?kbj.value:'',
        maxWeek:zc?Math.max(zc.options.length-1,1):25,
        slots:slots,
        slotSections:slotSections,
        courses:courses,
        exportUrl:ex
      });
    })()
    """#

    // MARK: - 通用分页采集

    /// 分页采集结束探针：全部页采满或提前放弃后返回 true。
    static let paginationReady = #"""
    (function(){ return (window.__qz && window.__qz.done === true) ? 'true' : 'false'; })()
    """#

    /// 分页采集器：安装 XHR 钩子后复用页面自身分页控件逐页读取，合并所有页数据。
    /// 不构造查询请求，也不依赖服务端单页 limit；complete 用于区分采满与提前放弃。
    static let paginationCollector = #"""
    (function(){
      var cfg=__CONFIG__;
      var MAX_PAGES=60;
      var state={done:false,complete:false,aborted:false,rows:[],cacheRows:[],domRows:[],count:0,stats:null,responses:0,
                 seen:{},seenCache:{},seenDom:{},lastClick:0,guard:null,tableId:'',pages:0,
                 accept:false,queryMatch:null,emptyResult:false};
      window.__qz=state;
      function resolveTableId(){
        if(cfg.tableId) return cfg.tableId;
        try{
          var c=window.layui&&window.layui.table&&window.layui.table.cache;
          if(c){ for(var id in c){ var a=c[id];
            if(a&&a.length&&typeof a[0]==='object'&&(!cfg.idKey||(cfg.idKey in a[0]))) return id;
          } }
        }catch(e){}
        var vs=document.querySelectorAll('.layui-table-view[lay-id]');
        return vs.length?vs[0].getAttribute('lay-id'):'';
      }
      state.tableId=resolveTableId();
      function readCount(){
        var v=document.querySelector('.layui-laypage-count');
        if(v){ var m=(v.textContent||'').match(/(\d+)/); if(m) return parseInt(m[1],10); }
        return 0;
      }
      function nextBtn(){
        var sel=state.tableId?'.layui-table-view[lay-id="'+state.tableId+'"] .layui-laypage-next:not(.layui-disabled)':'';
        var b=sel?document.querySelector(sel):null;
        return b||document.querySelector('.layui-laypage-next:not(.layui-disabled)');
      }
      function mergeRows(arr,seen,out){
        if(!arr||!arr.length) return 0;
        var added=0;
        for(var i=0;i<arr.length;i++){
          var r=arr[i]; if(!r) continue;
          var k=JSON.stringify(r);
          if(!seen[k]){ seen[k]=1; out.push(r); added++; }
        }
        return added;
      }
      function captureCache(){
        try{
          var c=window.layui&&window.layui.table&&window.layui.table.cache;
          if(!c) return;
          var arr=c[state.tableId];
          if(!arr&&cfg.idKey){
            for(var id in c){ var a=c[id];
              if(a&&a.length&&typeof a[0]==='object'&&(cfg.idKey in a[0])){ arr=a; state.tableId=id; break; }
            }
          }
          mergeRows(arr,state.seenCache,state.cacheRows);
        }catch(e){}
      }
      function captureDom(){
        if(!cfg.cols) return;
        var view=state.tableId?document.querySelector('.layui-table-view[lay-id="'+state.tableId+'"]'):null;
        view=view||document.querySelector('.layui-table-view');
        if(!view) return;
        var body=view.querySelector('.layui-table-body.layui-table-main')||view.querySelector('.layui-table-body');
        if(!body) return;
        var trs=body.querySelectorAll('tbody tr');
        for(var r=0;r<trs.length;r++){
          var tds=trs[r].querySelectorAll('td');
          if(tds.length<(cfg.minCols||cfg.cols)) continue;
          var cells=[];
          for(var j=0;j<cfg.cols&&j<tds.length;j++) cells.push((tds[j].textContent||'').replace(/\s+/g,' ').trim());
          var k=cells.join(String.fromCharCode(1));
          if(!state.seenDom[k]){ state.seenDom[k]=1; state.domRows.push(cells); }
        }
      }
      function finish(ok){
        if(state.done) return;
        state.done=true;
        state.complete=!!ok;
        state.aborted=!state.complete;
        if(state.guard) clearTimeout(state.guard);
      }
      function collectPage(){
        state.pages++;
        if(!state.emptyResult){ captureCache(); captureDom(); }
        if(!state.count&&!state.emptyResult) state.count=readCount();
        advance();
      }
      function advance(){
        if(state.done) return;
        if(state.emptyResult){ finish(true); return; }
        var total=state.count||readCount();
        var got=cfg.cols ? state.domRows.length : Math.max(state.rows.length,state.cacheRows.length,state.domRows.length);
        if(total>0&&got>=total){ finish(true); return; }
        if(state.responses>=MAX_PAGES){ finish(false); return; }
        var b=nextBtn();
        if(!b){ finish(got>0&&(total<=0||got>=total)); return; }
        var now=Date.now();
        if(now-state.lastClick<180){ setTimeout(advance,120); return; }
        state.lastClick=now;
        if(state.guard) clearTimeout(state.guard);
        state.guard=setTimeout(function(){ finish(false); },6000);
        b.click();
      }
      function hookXhr(){
        var oo=XMLHttpRequest.prototype.open, os=XMLHttpRequest.prototype.send;
        XMLHttpRequest.prototype.open=function(m,u){ this.__qzUrl=String(u||''); return oo.apply(this,arguments); };
        XMLHttpRequest.prototype.send=function(){
          var x=this;
          x.addEventListener('load',function(){
            if(x.__qzUrl.indexOf(cfg.urlKey)<0) return;
            if(!state.accept) return;
            if(state.queryMatch && !urlMatches(state.queryMatch,x.__qzUrl)) return;
            var d=null;
            try{ d=JSON.parse(x.responseText); }catch(e){ return; }
            if(!d||typeof d!=='object') return;
            state.responses++;
            var arr=Array.isArray(d)?d:(Array.isArray(d.data)?d.data:null);
            if(arr&&cfg.idKey&&arr.length&&typeof arr[0]==='object'&&!(cfg.idKey in arr[0])) return;
            if(arr) mergeRows(arr,state.seen,state.rows);
            if(arr&&arr.length===0&&d.count!=null&&!isNaN(Number(d.count))&&Number(d.count)===0) state.emptyResult=true;
            if(d.count!=null&&!isNaN(Number(d.count))) state.count=Math.max(state.count,Number(d.count));
            if(!state.count&&!state.emptyResult) state.count=readCount();
            if(d.pjxfjd!=null||d.jqpjf!=null||!state.stats) state.stats=d;
            if(state.guard) clearTimeout(state.guard);
            setTimeout(collectPage,200);
          });
          return os.apply(this,arguments);
        };
      }
      function urlMatches(m,raw){
        if(!m) return true;
        try{
          var u=new URL(String(raw||''),location.href);
          for(var k in m){
            if(!Object.prototype.hasOwnProperty.call(m,k)) continue;
            var actual=u.searchParams.get(k);
            var expected=String(m[k]);
            if(actual===null){
              if(expected!=='') return false;
              continue;
            }
            if(actual!==expected) return false;
          }
          return true;
        }catch(e){ return false; }
      }
      hookXhr();
      try{
        __QUERY__
        if(cfg.noQuery){ state.accept=true; setTimeout(collectPage,200); }
      }catch(e){ finish(false); }
      return 'started';
    })()
    """#

    private static func paginationCollectorJs(config: String, query: String) -> String {
        paginationCollector
            .replacingOccurrences(of: "__CONFIG__", with: config)
            .replacingOccurrences(of: "__QUERY__", with: query)
    }

    // MARK: - 考试安排

    static func examTrigger(term: String?, category: String?) -> String {
        let query = #"""
        (function(){
          var tries=0;
          function later(){ if(tries++<80) setTimeout(start,150); else finish(false); }
          function hasOpt(el,v){
            if(!el) return false;
            for(var i=0;i<el.options.length;i++){ if(el.options[i].value===v) return true; }
            return false;
          }
          function start(){
            var sel=document.querySelector('#xnxqid');
            var sel2=document.querySelector('#xqlb');
            if(!window.reloadTable||!window.layui||!window.layui.table||!window.layui.form){ later(); return; }
            var opts=null;
            try{ opts=window.layui.table.getOptions('dataTable'); }catch(e){}
            if(!opts){ later(); return; }
            var term='__TERM__';
            var cat='__CAT__';
            if(term && !hasOpt(sel,term)) term='';
            if(!term&&sel) term=sel.value;
            if(!term){ later(); return; }
            if(sel) sel.value=term;
            if(cat && !hasOpt(sel2,cat)) cat='';
            if(sel2){
              if(!hasOpt(sel2,cat)) cat=(sel2.value||'');
              sel2.value=cat;
            }
            window.__qz.accept=true;
            window.__qz.queryMatch={xnxqid:term,xqlb:cat};
            try{
              window.reloadTable({tableId:'dataTable',searchId:'dataSearch',url:'/jsxsd/xsks/xsksap_list',curr:1,params:{xnxqid:term,xqlb:cat}});
            }catch(e){ later(); }
          }
          start();
        })()
        """#
            .replacingOccurrences(of: "__TERM__", with: jsQuote(term ?? ""))
            .replacingOccurrences(of: "__CAT__", with: jsQuote(category ?? ""))
        return paginationCollectorJs(
            config: "{urlKey:'xsksap_list',tableId:'dataTable',cols:13,minCols:10}",
            query: query
        )
    }

    static let examCollect = #"""
    (function(){
      function opts(sel){
        var el=document.querySelector(sel);
        if(!el) return [];
        var out=[];
        for(var i=0;i<el.options.length;i++){
          var o=el.options[i];
          out.push({v:o.value,t:(o.textContent||'').trim()});
        }
        return out;
      }
      var headers=['序号','考试校区','考试时间','考试节次','考场','课程编号','课程名称','授课教师','座位号','准考证号','考试场次','考试类型','备注'];
      var out={isLogin:(document.title||'').indexOf('登录')>=0,terms:opts('#xnxqid'),categories:opts('#xqlb'),headers:headers,rows:[],error:'',diag:''};
      var sel=document.querySelector('#xnxqid');
      out.selectedTerm=sel?sel.value:'';
      var selCat=document.querySelector('#xqlb');
      out.selectedCategory=selCat?selCat.value:'';
      var tables=document.querySelectorAll('.layui-table');
      var target=null;
      for(var t=0;t<tables.length;t++){
        var trs=tables[t].querySelectorAll('tbody tr');
        var first=trs.length?trs[0]:null;
        if(first&&first.cells.length>=10){ target=tables[t]; break; }
      }
      var qz=window.__qz;
      if(qz){ out.complete=!!qz.complete; out.pages=qz.pages; out.total=qz.count; }
      if(qz&&qz.emptyResult){
        out.rows=[];
      }else if(qz&&qz.domRows&&qz.domRows.length){
        out.rows=qz.domRows.slice();
      }else if(target){
        var rows=target.querySelectorAll('tbody tr');
        for(var r=0;r<rows.length;r++){
          var tds=rows[r].querySelectorAll('td');
          if(tds.length<10) continue;
          var row=[];
          for(var j=0;j<13&&j<tds.length;j++){ row.push((tds[j].textContent||'').replace(/\s+/g,' ').trim()); }
          var joined=row.join('');
          if(joined.replace(/\s/g,'').length===0) continue;
          out.rows.push(row);
        }
      }
      if(out.rows.length===0&&!(qz&&qz.emptyResult)){
        var none=document.querySelector('.layui-none, .layui-table-empty');
        if(none){
          out.diag=(none.textContent||'').replace(/\s+/g,' ').trim().slice(0,100);
        }else{
          var view=document.querySelector('.layui-table-view');
          out.diag=view?(view.textContent||'').replace(/\s+/g,' ').trim().slice(0,100):'';
        }
      }
      return JSON.stringify(out);
    })()
    """#

    // MARK: - 个人成绩

    static func gradeTrigger(term: String?, kind: String?) -> String {
        let query = #"""
        (function(){
          var tries=0;
          function later(){ if(tries++<80) setTimeout(start,150); else finish(false); }
          function hasOpt(el,v){
            if(!el) return false;
            for(var i=0;i<el.options.length;i++){ if(el.options[i].value===v) return true; }
            return false;
          }
          function start(){
            var sel=document.querySelector('#xnxqid');
            var sel2=document.querySelector('#ksxz');
            if(!window.reloadTable||!window.layui||!window.layui.table||!window.layui.form){ later(); return; }
            var opts=null;
            try{ opts=window.layui.table.getOptions('dataTable'); }catch(e){}
            if(!opts){ later(); return; }
            var term='__TERM__', kind='__KIND__';
            if(term && !hasOpt(sel,term)) term='';
            if(!term&&sel) term=sel.value;
            if(!term){ later(); return; }
            if(sel) sel.value=term;
            if(sel2){
              if(!hasOpt(sel2,kind)) kind=(sel2.value||'');
              sel2.value=kind;
            }
            window.__qz.accept=true;
            window.__qz.queryMatch={xnxqid:term,ksxz:kind};
            try{
              window.reloadTable({tableId:'dataTable',searchId:'search',curr:1,params:{xnxqid:term,ksxz:kind}});
            }catch(e){ later(); }
          }
          start();
        })()
        """#
            .replacingOccurrences(of: "__TERM__", with: jsQuote(term ?? ""))
            .replacingOccurrences(of: "__KIND__", with: jsQuote(kind ?? ""))
        return paginationCollectorJs(
            config: "{urlKey:'xsgccj_list',tableId:'dataTable',idKey:'cj0703id'}",
            query: query
        )
    }

    static let gradeList = #"""
    (function(){
      function clean(s){ return (s||'').replace(/\s+/g,' ').trim(); }
      function opts(sel){
        var el=document.querySelector(sel);
        if(!el||!el.options) return [];
        var out=[];
        for(var i=0;i<el.options.length;i++) out.push({v:el.options[i].value,t:clean(el.options[i].textContent)});
        return out;
      }
      var out={items:[],terms:[],selectedTerm:'',kinds:[],selectedKind:'',isLogin:false,error:''};
      var s=document.querySelector('#xnxqid'); out.selectedTerm=s?s.value:'';
      var k=document.querySelector('#ksxz'); out.selectedKind=k?k.value:'';
      out.terms=opts('#xnxqid'); out.kinds=opts('#ksxz');
      out.isLogin=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'))||
                  (document.title||'').indexOf('登录')>=0;

      function pushItems(arr){
        if(!arr||!arr.length||typeof arr[0]!=='object') return;
        var keys=Object.keys(arr[0]);
        if(keys.indexOf('cj0703id')<0) return;
        for(var r=0;r<arr.length;r++){
          var row=arr[r];
          if(!row||!row.cj0703id) continue;
          out.items.push({
            id:String(row.cj0703id),
            qxmc:String(row.qxmc||row.xqmc||''),
            kch:String(row.kch||''),
            kcmc:String(row.kcmc||''),
            xf:String(row.xf||''),
            zxs:String(row.zxs||''),
            khfs:String(row.khfs||''),
            kcsx:String(row.kcsx||'')
          });
        }
      }
      var qz=window.__qz;
      if(qz){ out.complete=!!qz.complete; out.pages=qz.pages; out.total=qz.count; }
      if(qz&&qz.emptyResult){
        out.items=[];
      }else if(qz&&qz.cacheRows&&qz.cacheRows.length){
        pushItems(qz.cacheRows);
      }else{
        var docs=[{w:window,d:document}];
        var ifs=document.querySelectorAll('iframe');
        for(var i=0;i<ifs.length;i++){
          try{ var cd=ifs[i].contentDocument; if(cd&&cd.body) docs.push({w:ifs[i].contentWindow,d:cd}); }catch(e){}
        }
        for(var d=0;d<docs.length&&!out.items.length;d++){
          var cache=docs[d].w&&docs[d].w.layui&&docs[d].w.layui.table&&docs[d].w.layui.table.cache;
          if(!cache) continue;
          for(var id in cache){
            if(!Object.prototype.hasOwnProperty.call(cache,id)) continue;
            pushItems(cache[id]);
            if(out.items.length) break;
          }
        }
      }
      return JSON.stringify(out);
    })()
    """#

    /// 成绩详情：.score-item 为分项，.total-score 为总成绩，.note 为说明。
    static let gradeScores = #"""
    (function(){
      function clean(s){ return (s||'').replace(/\s+/g,' ').trim(); }
      var out={items:[],total:'',note:'',ok:false};
      try{
        var nodes=document.querySelectorAll('.score-item');
        for(var i=0;i<nodes.length;i++){
          var t=clean(nodes[i].textContent||'');
          if(t) out.items.push(t);
        }
        var tt=document.querySelector('.total-score'); if(tt) out.total=clean(tt.textContent||'');
        var nt=document.querySelector('.note'); if(nt) out.note=clean(nt.textContent||'');
        out.ok=out.items.length>0||!!out.total||!!out.note;
      }catch(e){}
      return JSON.stringify(out);
    })()
    """#

    static let scoreReady = #"""
    (function(){
      function has(doc){
        try{
          return doc.querySelector('.score-item')||doc.querySelector('.total-score')||doc.querySelector('.note');
        }catch(e){ return false; }
      }
      if(has(document)) return 'true';
      try{
        var ifs=document.querySelectorAll('iframe');
        for(var i=0;i<ifs.length;i++){ if(has(ifs[i].contentDocument)) return 'true'; }
      }catch(e){}
      return 'false';
    })()
    """#

    // MARK: - 课程成绩查询

    static func courseScoreTrigger(filters: CourseScoreFilters) -> String {
        let values: [(String, String)] = [
            ("zytype", filters.zytype),
            ("kksj", filters.kksj),
            ("kcxz", filters.kcxz),
            ("kcsx", filters.kcsx),
            ("xsfs", filters.xsfs),
            ("kcmc", filters.kcmc)
        ]
        let query = #"""
        (function(){
          var tries=0;
          function later(){ if(tries++<80) setTimeout(start,150); else finish(false); }
          function start(){
            if(!window.reloadTable||!window.layui||!window.layui.table||!window.layui.form){ later(); return; }
            var opts=null;
            try{ opts=window.layui.table.getOptions('cjcx_table'); }catch(e){}
            if(!opts){ later(); return; }
            var values=__VALUES__;
            for(var k in values){
              var el=document.getElementById(k);
              if(el) el.value=values[k];
            }
            window.__qz.accept=true;
            window.__qz.queryMatch=values;
            try{
              window.reloadTable({tableId:'cjcx_table',searchId:'dataSearch',url:'/jsxsd/kscj/cjcx_list?xs0101id=',curr:1,params:values});
            }catch(e){ later(); }
          }
          start();
        })()
        """#
            .replacingOccurrences(of: "__VALUES__", with: jsObject(values))
        return paginationCollectorJs(
            config: "{urlKey:'cjcx_list',tableId:'cjcx_table'}",
            query: query
        )
    }

    static let courseScoreList = #"""
    (function(){
      function clean(s){ return (s==null?'':String(s)).replace(/\s+/g,' ').trim(); }
      function opts(sel){
        var el=document.querySelector(sel); if(!el||!el.options) return [];
        var out=[];
        for(var i=0;i<el.options.length;i++) out.push({v:el.options[i].value,t:clean(el.options[i].textContent)});
        return out;
      }
      var out={zytypes:[],terms:[],kcxzs:[],kcsxs:[],xsfs:[],headers:[],rows:[],refs:[],stats:{},isLogin:false,error:''};
      out.zytypes=opts('#zytype'); out.terms=opts('#kksj'); out.kcxzs=opts('#kcxz');
      out.kcsxs=opts('#kcsx'); out.xsfs=opts('#xsfs');
      out.isLogin=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'))||
                  (document.title||'').indexOf('登录')>=0;

      function statVal(sel){
        var el=document.querySelector(sel); if(!el) return {v:'',r:''};
        var pm=el.querySelector('.pm'); if(pm) pm.parentNode.removeChild(pm);
        var r=pm?clean(pm.textContent).replace(/[（）()]/g,''):'';
        return {v:clean(el.textContent),r:r};
      }
      var p=statVal('#pjxfjd'), j=statVal('#jqpjf'), b=statVal('#bxjqpjf'), s=statVal('#sspjf');
      var qz=window.__qz;
      if(qz){ out.complete=!!qz.complete; out.pages=qz.pages; out.total=qz.count; }
      var d=(qz&&qz.stats)||{};
      var st=(d&&typeof d==='object')?d:{};
      function pick(a,b){ return a!=null&&a!==''?clean(a):b; }
      out.stats={
        pjxfjd:pick(st.pjxfjd,p.v), jqpjf:pick(st.jqpjf,j.v), jqpjfpm:pick(st.jqpjfpm,j.r),
        bxjqpjf:pick(st.bxjqpjf,b.v), bxjqpjfpm:pick(st.bxjqpjfpm,b.r), sspjf:pick(st.sspjf,s.v)
      };

      var keys=['xnxqid','kch','kc_mc','ksdw','zcjstr','cjbs','xf','zxs','jd','bcxq','ksfs','ksxz','kcsx','kcxzmc','txklb'];
      out.headers=['开课学期','课程编号','课程名称','开课单位','成绩','成绩标识','学分','总学时','绩点','补重学期','考核方式','考试性质','课程属性','课程性质','通选课类别'];

      var arr=(qz&&qz.rows&&qz.rows.length)?qz.rows:((d&&Array.isArray(d.data)&&d.data.length)?d.data:null);
      if(qz&&qz.emptyResult){
        arr=[];
      }else if(!arr){
        try{
          var c=window.layui&&window.layui.table&&window.layui.table.cache;
          if(c){ for(var id in c){
            var a=c[id];
            if(a&&a.length&&typeof a[0]==='object'&&('kc_mc' in a[0])){ arr=a; break; }
          } }
        }catch(e){}
      }
      if(!arr||!arr.length){
        out.error=(st.code!=null&&st.code!=0&&st.msg)?clean(st.msg):'';
        return JSON.stringify(out);
      }
      for(var i=0;i<arr.length;i++){
        var row=arr[i]; if(!row) continue;
        var cells=[];
        for(var k=0;k<keys.length;k++) cells.push(clean(row[keys[k]]));
        out.rows.push(cells);
        out.refs.push({
          xs0101id:String(row.xs0101id||''), jx0404id:String(row.jx0404id||''),
          cj0708id:String(row.cj0708id||''), zcj:String(row.zcj||'')
        });
      }
      return JSON.stringify(out);
    })()
    """#

    // MARK: - 培养方案

    static func trainingPlanTrigger(filters: TrainingPlanFilters) -> String {
        let values: [(String, String)] = [
            ("kkxq", filters.kkxq),
            ("kcxx", filters.kcxx)
        ]
        let query = #"""
        (function(){
          var tries=0;
          function later(){ if(tries++<80) setTimeout(start,150); else finish(false); }
          function start(){
            if(!window.reloadTable||!window.layui||!window.layui.table||!window.layui.form){ later(); return; }
            var opts=null;
            try{ opts=window.layui.table.getOptions('dataTable'); }catch(e){}
            if(!opts){ later(); return; }
            var values=__VALUES__;
            for(var k in values){
              var el=document.getElementById(k);
              if(el) el.value=values[k];
            }
            window.__qz.accept=true;
            window.__qz.queryMatch=values;
            try{
              window.reloadTable({tableId:'dataTable',searchId:'search',curr:1,params:values});
            }catch(e){ later(); }
          }
          start();
        })()
        """#
            .replacingOccurrences(of: "__VALUES__", with: jsObject(values))
        return paginationCollectorJs(
            config: "{urlKey:'pyfa_query',tableId:'dataTable'}",
            query: query
        )
    }

    static let trainingPlanCollect = #"""
    (function(){
      function clean(s){ return (s==null?'':String(s)).replace(/\s+/g,' ').trim(); }
      var out={terms:[],headers:[],rows:[],totalCredits:0,totalHours:0,error:'',isLogin:false};
      var sel=document.querySelector('#kkxq');
      if(sel&&sel.options){
        for(var i=0;i<sel.options.length;i++){
          var v=clean(sel.options[i].value), t=clean(sel.options[i].textContent);
          if(v&&t) out.terms.push({v:v,t:t});
        }
      }
      out.isLogin=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'))||
                  (document.title||'').indexOf('登录')>=0;
      var qz=window.__qz;
      if(qz){ out.complete=!!qz.complete; out.pages=qz.pages; out.total=qz.count; }
      var d=(qz&&qz.stats)||{};
      var arr=null;
      if(qz&&qz.emptyResult){
        arr=[];
      }else{
        if(qz&&qz.rows&&qz.rows.length) arr=qz.rows;
        else if(d&&d.data&&d.data.length) arr=d.data;
        else if(d&&Array.isArray(d)&&d.length) arr=d;
      }
      if(!arr&&!(qz&&qz.emptyResult)){
        try{
          var c=window.layui&&window.layui.table&&window.layui.table.cache;
          if(c&&c['dataTable']&&c['dataTable'].length) arr=c['dataTable'];
        }catch(e){}
      }
      if(!arr||!arr.length){
        var code=d&&d.code;
        out.error=(code!=null&&code!==0&&code!=='0'&&d.msg)?clean(d.msg):'';
        return JSON.stringify(out);
      }
      out.headers=['开课学期','课程编号','课程名称','开课单位','学分','总学时','考核方式','课程性质','课程属性','考试'];
      var keys=['kkxq','kch','kc_mc','yx_mc','xf','zxs','khlb_mc','kcxz_mc','kclb_mc','sfks'];
      for(var i=0;i<arr.length;i++){
        var r=arr[i]; if(!r) continue;
        var cells=[];
        for(var k=0;k<keys.length;k++) cells.push(clean(r[keys[k]]));
        out.rows.push(cells);
        var xf=parseFloat(r.xf), zxs=parseInt(r.zxs,10);
        if(!isNaN(xf)) out.totalCredits+=xf;
        if(!isNaN(zxs)) out.totalHours+=zxs;
      }
      out.totalCredits=Math.round(out.totalCredits*10)/10;
      return JSON.stringify(out);
    })()
    """#

    // MARK: - 页面源码 / 调试

    static let pageSource = #"""
    (function(){ return document.documentElement ? document.documentElement.outerHTML : ''; })()
    """#

    static let pageText = #"""
    (function(){ return document.body ? (document.body.innerText||'') : ''; })()
    """#

    static let loginFormOnly = #"""
    (function(){
      return !!(document.getElementById('userAccount')&&document.getElementById('userPassword'));
    })()
    """#

    /// 提取教务页面所有下拉筛选项（id -> [{value,label}]）。
    static let formSelectOptions = #"""
    (function(){
      var out={login:!!(document.getElementById('userAccount')&&document.getElementById('userPassword')),selects:{}};
      var selects=document.querySelectorAll('select');
      for(var i=0;i<selects.length;i++){
        var s=selects[i];
        if(!s.id) continue;
        var arr=[];
        for(var j=0;j<s.options.length;j++){
          arr.push({value:s.options[j].value,label:(s.options[j].textContent||'').replace(/\s+/g,' ').trim()});
        }
        out.selects[s.id]=arr;
      }
      return JSON.stringify(out);
    })()
    """#

    /// 学业完成情况 iframe：提取学分总览、公选课要求和各课程性质明细。
    static let academicProgress = #"""
    (function(){
      function clean(s){ return String(s==null?'':s).replace(/\s+/g,' ').trim(); }
      function subTable(sub){
        var headerEl=sub.querySelector('.sub-table-header-tr');
        var headers=headerEl?Array.from(headerEl.querySelectorAll('.header-th-cell')).map(function(e){return clean(e.innerText);}):[];
        var rows=Array.from(sub.querySelectorAll(':scope > .list-tr')).map(function(row){
          return Array.from(row.querySelectorAll('.list-td-cell')).map(function(e){return clean(e.innerText);});
        });
        return {headers:headers,rows:rows};
      }
      var out={
        login:!!(document.getElementById('userAccount')&&document.getElementById('userPassword')),
        hasPlan:!!document.querySelector('.mod-curriculum-system'),
        title:'',summaryHeaders:[],summaryRows:[],electiveHeaders:[],electiveRows:[],sections:[]
      };
      var titleEl=document.querySelector('.header-item-text');
      out.title=clean(titleEl&&titleEl.innerText);
      var total=document.querySelector('.total-list');
      if(total){
        var head=total.querySelector(':scope > .list-header-tr');
        if(head) out.summaryHeaders=Array.from(head.querySelectorAll('.header-th-cell')).map(function(e){return clean(e.innerText);});
        out.summaryRows=Array.from(total.children).filter(function(el){
          return el.classList && (el.classList.contains('list-tr')||el.classList.contains('total-tr'));
        }).map(function(row){
          return Array.from(row.querySelectorAll('.list-td-cell')).map(function(e){return clean(e.innerText);});
        });
      }
      var subs=Array.from(document.querySelectorAll('.sub-table'));
      var elective=null;
      for(var i=0;i<subs.length;i++){
        var first=headCell(subs[i]);
        if(first==='公选课'){ elective=subs[i]; break; }
      }
      if(elective){
        var electionData=subTable(elective);
        out.electiveHeaders=electionData.headers;
        out.electiveRows=electionData.rows;
      }
      var sectionTitles=Array.from(document.querySelectorAll('.header-content-title'));
      for(var j=0;j<sectionTitles.length;j++){
        var ht=sectionTitles[j];
        var sectionEl=ht.closest('.mod-item-detail');
        if(!sectionEl) continue;
        var directSub=null;
        for(var k=0;k<sectionEl.children.length;k++){
          var child=sectionEl.children[k];
          if(child.classList && child.classList.contains('sub-table')){ directSub=child; break; }
        }
        var data=directSub?subTable(directSub):{headers:[],rows:[]};
        var prefixEl=ht.querySelector('.header-title-text');
        var nameEls=Array.from(ht.querySelectorAll('.header-title-blod.jClassName'));
        var nameEl=null;
        for(var n=0;n<nameEls.length;n++){
          if(clean(nameEls[n].innerText).length>0){ nameEl=nameEls[n]; break; }
        }
        var reqEl=ht.querySelector('.study-info-label');
        var completed='',remaining='';
        var items=Array.from(ht.querySelectorAll('.study-number-item'));
        for(var m=0;m<items.length;m++){
          var item=items[m];
          var label=clean(Array.from(item.childNodes).filter(function(node){return node.nodeType===3;}).map(function(node){return node.textContent;}).join(' '));
          var valEl=item.querySelector('.study-number');
          var val=clean(valEl&&valEl.innerText);
          if(label.indexOf('已修')>=0) completed=val;
          if(label.indexOf('还需')>=0) remaining=val;
        }
        var progress=0;
        var bar=ht.querySelector('.layui-progress-bar');
        if(bar){
          var style=bar.getAttribute('style')||'';
          var match=style.match(/width\s*:\s*([0-9.]+)%/);
          if(match) progress=parseFloat(match[1]);
        }
        out.sections.push({
          prefix:clean(prefixEl&&prefixEl.innerText).replace(/[:：]\s*$/,''),
          name:clean(nameEl&&nameEl.innerText),
          requirement:clean(reqEl&&reqEl.innerText),
          completed:completed,
          remaining:remaining,
          progress:progress,
          headers:data.headers,
          rows:data.rows
        });
      }
      return JSON.stringify(out);
      function headCell(sub){
        var e=sub.querySelector('.sub-table-header-tr .header-th-cell');
        return clean(e&&e.innerText);
      }
    })()
    """#

    /// 教室使用情况入口页表单选项与默认值。
    static let classroomFormOptions = #"""
    (function(){
      function opts(id){
        var s=document.getElementById(id); var out=[];
        if(!s||!s.options) return out;
        for(var i=0;i<s.options.length;i++){
          var v=String(s.options[i].value||'').replace(/^\s+|\s+$/g,'');
          var t=String(s.options[i].textContent||'').replace(/\s+/g,' ').replace(/^\s+|\s+$/g,'');
          out.push({v:v,t:t});
        }
        return out;
      }
      function val(id){var e=document.getElementById(id);return e?String(e.value||''):'';}
      var isLogin=!!(document.getElementById('userAccount')&&document.getElementById('userPassword'))||(document.title||'').indexOf('登录')>=0;
      return {
        isLogin:isLogin,
        terms:opts('xnxq'),modes:opts('kbjcmsid'),campuses:opts('xqbh'),roomTypes:opts('jslx'),
        operators:opts('bjfh'),units:opts('yx'),
        xnxqh:val('xnxqh')||val('xnxq'),jyms:val('jyms')||'0',kbjcmsid:val('kbjcmsid'),
        xqbh:val('xqbh'),jxqbh:val('jxqbh'),jxlbh:val('jxlbh'),jsbh:val('jsbh'),jslx:val('jslx'),
        bjfh:val('bjfh')||'=',yx:val('yx'),selectZc:val('selectZc'),selectXq:val('selectXq'),selectJc:val('selectJc')
      };
    })()
    """#

    /// 在当前页面内用 POST 表单读取接口（教室矩阵等需要 POST 的接口）。
    static func fetchFormText(url: String, form: [(String, String)]) -> String {
        #"""
        (function(){
          window.__ft={done:false,ok:false,status:0,ct:'',text:'',login:false,error:''};
          fetch(__URL__,{
            method:'POST',
            credentials:'include',
            headers:{
              'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8',
              'X-Requested-With':'XMLHttpRequest',
              'Accept':'application/json, text/javascript, */*; q=0.01'
            },
            body:new URLSearchParams(__FORM__).toString()
          }).then(function(r){
            window.__ft.status=r.status;
            window.__ft.ct=r.headers.get('content-type')||'';
            window.__ft.ok=r.ok;
            return r.text();
          }).then(function(t){
            window.__ft.text=t;
            window.__ft.login=t.indexOf('userAccount')>=0&&t.indexOf('userPassword')>=0;
            window.__ft.done=true;
          }).catch(function(e){
            window.__ft.error=String(e);
            window.__ft.done=true;
          });
          return 'started';
        })()
        """#
            .replacingOccurrences(of: "__URL__", with: jsonString(url))
            .replacingOccurrences(of: "__FORM__", with: jsObject(form))
    }

    /// 在登录页面内用 fetch 读取文本/JSON 接口，结果放在 window.__ft（同源 Cookie + AJAX 头）。
    static func fetchText(url: String) -> String {
        #"""
        (function(){
          window.__ft={done:false,ok:false,status:0,ct:'',text:'',login:false,error:''};
          fetch(__URL__,{
            credentials:'include',
            headers:{'X-Requested-With':'XMLHttpRequest','Accept':'application/json, text/html, */*; q=0.01'}
          }).then(function(r){
            window.__ft.status=r.status;
            window.__ft.ct=r.headers.get('content-type')||'';
            window.__ft.ok=r.ok;
            return r.text();
          }).then(function(t){
            window.__ft.text=t;
            window.__ft.login=t.indexOf('userAccount')>=0&&t.indexOf('userPassword')>=0;
            window.__ft.done=true;
          }).catch(function(e){
            window.__ft.error=String(e);
            window.__ft.done=true;
          });
          return 'started';
        })()
        """#
            .replacingOccurrences(of: "__URL__", with: jsonString(url))
    }

    /// 在当前已登录页面内下载教务文件（如课表导出），结果放在 window.__dl。
    static func downloadFile(url: String) -> String {
        #"""
        (function(){
          window.__dl={done:false,ok:false,status:0,b64:'',msg:''};
          fetch(__URL__,{credentials:'include'}).then(function(r){
            window.__dl.status=r.status;
            var ct=(r.headers.get('content-type')||'').toLowerCase();
            if(!r.ok){ window.__dl.done=true; window.__dl.msg='HTTP '+r.status; return null; }
            if(ct.indexOf('text/html')>=0){
              return r.text().then(function(t){
                if(t.indexOf('userAccount')>=0||t.indexOf('userPassword')>=0){
                  window.__dl.done=true; window.__dl.msg='登录已失效';
                }else{
                  window.__dl.done=true; window.__dl.msg='返回了网页而不是文件';
                }
              });
            }
            return r.arrayBuffer().then(function(b){
              var bytes=new Uint8Array(b); var binary=''; var chunk=0x8000;
              for(var i=0;i<bytes.length;i+=chunk){
                binary+=String.fromCharCode.apply(null,bytes.subarray(i,i+chunk));
              }
              window.__dl.b64=btoa(binary);
              window.__dl.ok=true;
              window.__dl.done=true;
            });
          }).catch(function(e){
            window.__dl.done=true;
            window.__dl.msg=String(e);
          });
          return 'started';
        })()
        """#
            .replacingOccurrences(of: "__URL__", with: jsonString(url))
    }

    // MARK: - 各类课表查询（旧版）

    /// 读取旧版课表查询表单中的学期与时间模式选项。
    static let legacyTimetableMeta = #"""
    (function(){
      try{
        function opts(id){
          var e=document.getElementById(id);
          if(!e) return [];
          var out=[];
          for(var i=0;i<e.options.length;i++){
            var o=e.options[i];
            var v=o.value||'';
            if(v==='') continue;
            out.push({value:v,label:(o.text||'').replace(/\s+/g,' ').trim()});
          }
          return out;
        }
        var t=document.getElementById('xnxq01id');
        var m=document.getElementById('kbjcmsid');
        return JSON.stringify({
          login:!!(document.getElementById('userAccount')&&document.getElementById('userPassword')),
          hasForm:!!document.getElementById('Form1'),
          terms:opts('xnxq01id'),
          modes:opts('kbjcmsid'),
          selectedTerm:t?t.value:'',
          selectedMode:m?m.value:''
        });
      }catch(e){
        return JSON.stringify({login:false,hasForm:false,error:String(e)});
      }
    })()
    """#

    /// 等待旧版课表列表 iframe 中的 layui 数据就绪。
    static let legacyTimetableReady = #"""
    (function(){
      try{
        var f=document.getElementById('legacyResultFrame');
        if(!f) return 'false';
        var w=f.contentWindow,d=f.contentDocument;
        if(!d) return 'false';
        if(d.getElementById('userAccount')&&d.getElementById('userPassword')) return 'true';
        if(w&&w.qz_option&&w.qz_option.data) return 'true';
        if(d.getElementById('dataTables')&&d.getElementById('dataTotal')) return 'true';
        return 'false';
      }catch(e){ return 'false'; }
    })()
    """#

    /// 从旧版课表列表页的 qz_option.data 中提取结构化课程行。
    static let legacyTimetableExtract = #"""
    (function(){
      try{
        if(document.getElementById('userAccount')&&document.getElementById('userPassword')) return JSON.stringify({login:true});
        if(window.__legacyKbError) return JSON.stringify({error:String(window.__legacyKbError)});
        var f=document.getElementById('legacyResultFrame');
        if(!f) return JSON.stringify({error:'noresult'});
        var w=f.contentWindow,d=f.contentDocument;
        if(!d) return JSON.stringify({error:'noresult'});
        if(d.getElementById('userAccount')&&d.getElementById('userPassword')) return JSON.stringify({login:true});
        var opt=null;
        try{ opt=w.qz_option; }catch(e){}
        if(!opt||!Array.isArray(opt.data)) return JSON.stringify({error:'noresult'});
        var rows=opt.data;
        var total=rows.length;
        var t=d.getElementById('dataTotal');
        if(t){ var n=parseInt(t.value||'0',10); if(!isNaN(n)) total=n; }
        return JSON.stringify({rows:rows,total:total});
      }catch(e){
        return JSON.stringify({error:'noresult'});
      }
    })()
    """#

    /// 在旧版课表查询页中注入结果 iframe、写入查询条件并提交到列表接口。
    static func legacyTimetableSetup(
        kind: String,
        queryID: String,
        name: String,
        year: String,
        term: String,
        mode: String,
        startWeek: String,
        endWeek: String
    ) -> String {
        let entityJS: String
        switch kind {
        case LegacyTimetableKind.className.rawValue:
            entityJS = """
            setSelect('bjbh', qid, qname);
            setAll('#xx04id, [name="xx04id"]', qid);
            setAll('#bjmc, [name="bjmc"]', qname);
            setAll('#xx04mc, [name="xx04mc"]', qname);
            setAll('#bjxx, [name="bjxx"]', qname);
            """
        case LegacyTimetableKind.teacher.rawValue:
            entityJS = """
            setSelect('teacherID', qid, qname);
            setAll('#jg0101id, [name="jg0101id"]', qid);
            setAll('#jg0101mc, [name="jg0101mc"]', qname);
            """
        case LegacyTimetableKind.classroom.rawValue:
            entityJS = """
            setSelect('classroomID', qid, qname);
            setAll('#jx0601id, [name="jx0601id"]', qid);
            setAll('#jx0601mc, [name="jx0601mc"]', qname);
            """
        case LegacyTimetableKind.course.rawValue:
            entityJS = """
            setSelect('kcID', qid, qname);
            setAll('#jx02id, [name="jx02id"]', qid);
            setAll('#jx02mc, [name="jx02mc"]', qname);
            """
        case LegacyTimetableKind.student.rawValue:
            entityJS = """
            setAll('#xs0101id, [name="xs0101id"]', qid);
            setAll('#xs0101xm, [name="xs0101xm"]', qname);
            """
        case LegacyTimetableKind.major.rawValue:
            entityJS = """
            setSelect('zy', qid, qname);
            setAll('#zyxx, [name="zyxx"]', qname);
            setSelect('rxnf', qyear, qyear);
            """
        default:
            entityJS = ""
        }
        return """
        (function(){
          var qid=\(jsonString(queryID)), qname=\(jsonString(name)), qyear=\(jsonString(year));
          var term=\(jsonString(term)), mode=\(jsonString(mode)), weekStart=\(jsonString(startWeek)), weekEnd=\(jsonString(endWeek));
          function setAll(sel,val){
            var els=[];
            try{ els=Array.prototype.slice.call(document.querySelectorAll(sel)); }catch(e){}
            for(var i=0;i<els.length;i++){
              var el=els[i];
              if(el.tagName==='SELECT'){
                var ok=false;
                for(var j=0;j<el.options.length;j++){ if(el.options[j].value===val){ ok=true; break; } }
                if(!ok){ var o=document.createElement('option'); o.value=val; o.text=val; el.add(o,0); }
                el.value=val;
              }else{
                el.value=val;
              }
            }
          }
          function setSelect(id,val,label){
            var el=document.getElementById(id);
            if(!el) return;
            if(el.tagName==='SELECT'){
              var ok=false;
              for(var j=0;j<el.options.length;j++){ if(el.options[j].value===val){ ok=true; break; } }
              if(!ok){ var o=document.createElement('option'); o.value=val; o.text=label; el.add(o,0); }
              el.value=val;
            }else{
              el.value=val;
            }
          }
          window.__legacyKbError='';
          var form=document.getElementById('Form1');
          if(!form){
            window.__legacyKbError=(document.getElementById('userAccount')&&document.getElementById('userPassword'))?'login':'noform';
            return window.__legacyKbError;
          }
          var ifr=document.getElementById('legacyResultFrame');
          if(!ifr){
            ifr=document.createElement('iframe');
            ifr.id='legacyResultFrame';
            ifr.name='legacyResultFrame';
            ifr.style.display='none';
            document.body.appendChild(ifr);
          }
          form.target='legacyResultFrame';
          form.action='/jiaowu/pkgl/llsykb/llsykb_list.htmlx?nologin=0&pageSize=1000&PageNum=1';
          \(entityJS)
          setAll('#xnxq01id, [name="xnxq01id"]', term);
          setAll('#kbjcmsid, [name="kbjcmsid"]', mode);
          setAll('#zc, #skzc, [name="zc"]', weekStart);
          setAll('#jszc, [name="jszc"]', weekEnd);
          form.submit();
          return 'submitted';
        })()
        """
    }

    // MARK: - 按时间课表查询（旧版）

    /// 读取按时间查询表单中的学期与时间模式选项。
    static let legacyTimeMeta = #"""
    (function(){
      try{
        function opts(id){
          var e=document.getElementById(id);
          if(!e) return [];
          var out=[];
          for(var i=0;i<e.options.length;i++){
            var o=e.options[i];
            var v=o.value||'';
            if(v==='') continue;
            out.push({value:v,label:(o.text||'').replace(/\s+/g,' ').trim()});
          }
          return out;
        }
        var t=document.getElementById('xnxqh');
        var m=document.getElementById('kbjcmsid');
        return JSON.stringify({
          login:!!(document.getElementById('userAccount')&&document.getElementById('userPassword')),
          hasForm:!!document.getElementById('Form1'),
          terms:opts('xnxqh'),
          modes:opts('kbjcmsid'),
          selectedTerm:t?t.value:'',
          selectedMode:m?m.value:''
        });
      }catch(e){
        return JSON.stringify({login:false,hasForm:false,error:String(e)});
      }
    })()
    """#

    /// 等待按时间查询结果 iframe 就绪。
    static let legacyTimeReady = #"""
    (function(){
      try{
        if(!window.__legacyTimeSubmitted) return 'false';
        var f=document.getElementById('fcenter');
        if(!f) return 'false';
        var w=f.contentWindow,d=f.contentDocument;
        if(!d) return 'false';
        if(d.getElementById('userAccount')&&d.getElementById('userPassword')) return 'true';
        if(w&&w.qz_option&&w.qz_option.data) return 'true';
        return 'false';
      }catch(e){ return 'false'; }
    })()
    """#

    /// 从按时间查询结果页提取课程行，并统一成列表字段，便于原生卡片复用。
    static let legacyTimeExtract = #"""
    (function(){
      try{
        if(document.getElementById('userAccount')&&document.getElementById('userPassword')) return JSON.stringify({login:true});
        if(window.__legacyTimeError) return JSON.stringify({error:String(window.__legacyTimeError)});
        var f=document.getElementById('fcenter');
        if(!f) return JSON.stringify({error:'noresult'});
        var w=f.contentWindow,d=f.contentDocument;
        if(!d) return JSON.stringify({error:'noresult'});
        if(d.getElementById('userAccount')&&d.getElementById('userPassword')) return JSON.stringify({login:true});
        var opt=null;
        try{ opt=w.qz_option; }catch(e){}
        if(!opt||!Array.isArray(opt.data)) return JSON.stringify({error:'noresult'});
        function cleanHtmlText(html){
          var wrap=document.createElement('div');
          wrap.innerHTML=html||'';
          var links=wrap.querySelectorAll('a');
          if(links.length){
            var names=[];
            for(var i=0;i<links.length;i++){
              var t=(links[i].textContent||links[i].getAttribute('title')||'')
                .replace(/\s*\[[^\]]*\]\s*$/,'')
                .replace(/\s+/g,' ')
                .trim();
              if(t) names.push(t);
            }
            if(names.length) return names.join('、');
          }
          return (wrap.textContent||'')
            .replace(/\s*\[[^\]]*\]\s*$/,'')
            .replace(/\s+/g,' ')
            .trim();
        }
        var raw=opt.data, rows=[];
        for(var i=0;i<raw.length;i++){
          var r=raw[i]||{};
          var kcsj=String(r.KCSJ||'');
          var xq=String(r.xq||'').trim();
          if(kcsj.length>=5 && xq.length===1 && /^[1-7]$/.test(xq)){
            kcsj=xq+kcsj.substring(1);
          }
          rows.push({
            ind:String(r.ind!==undefined?r.ind:(r.C_Select||'')),
            kcmc:String(r.Kcmc||r.kcmc||''),
            ktmc:String(r.bjmc||r.ktmc||''),
            jg0101mc:cleanHtmlText(r.Jsxm||r.jg0101mc||''),
            Jsdw:String(r.Jsdw||''),
            KCSJ:kcsj,
            jx0601mc:cleanHtmlText(r.jsmc||r.jx0601mc||''),
            KKZC:String(r.KKZC||''),
            SJBZ:String(r.SJBZMC||r.SJBZ||''),
            fzmc:String(r.fzm||r.fzmc||''),
            kcsx:String(r.kcsx||''),
            kcxz:String(r.Kcxz||r.kcxz||''),
            jx0404id:String(r.jx0404id||''),
            kch:String(r.kch||''),
            xkrs:String(r.xkrs||''),
            PKRS:String(r.PKRS||'')
          });
        }
        var total=rows.length;
        var t=d.getElementById('dataTotal');
        if(t){ var n=parseInt(t.value||'0',10); if(!isNaN(n)) total=n; }
        return JSON.stringify({rows:rows,total:total});
      }catch(e){
        return JSON.stringify({error:'noresult'});
      }
    })()
    """#

    /// 在按时间查询页面填入条件、清空旧结果并提交到 fcenter。
    static func legacyTimeSetup(
        term: String,
        mode: String,
        startWeek: String,
        endWeek: String,
        weekdayStart: String,
        weekdayEnd: String,
        periodStart: String,
        periodEnd: String,
        courseName: String
    ) -> String {
        """
        (function(){
          var term=\(jsonString(term)), mode=\(jsonString(mode));
          var startWeek=\(jsonString(startWeek)), endWeek=\(jsonString(endWeek));
          var weekdayStart=\(jsonString(weekdayStart)), weekdayEnd=\(jsonString(weekdayEnd));
          var periodStart=\(jsonString(periodStart)), periodEnd=\(jsonString(periodEnd));
          var courseName=\(jsonString(courseName));
          function setAll(sel,val){
            var els=[];
            try{ els=Array.prototype.slice.call(document.querySelectorAll(sel)); }catch(e){}
            for(var i=0;i<els.length;i++){
              var el=els[i];
              if(el.tagName==='SELECT'){
                var ok=false;
                for(var j=0;j<el.options.length;j++){ if(el.options[j].value===val){ ok=true; break; } }
                if(!ok){ var o=document.createElement('option'); o.value=val; o.text=val; el.add(o,0); }
                el.value=val;
              }else{
                el.value=val;
              }
            }
          }
          window.__legacyTimeError='';
          var form=document.getElementById('Form1');
          if(!form){
            window.__legacyTimeError=(document.getElementById('userAccount')&&document.getElementById('userPassword'))?'login':'noform';
            return window.__legacyTimeError;
          }
          setAll('#xnxqh, [name="xnxqh"]', term);
          setAll('#kbjcmsid, [name="kbjcmsid"]', mode);
          setAll('#zc, [name="zc"]', startWeek);
          setAll('#jszc, [name="jszc"]', endWeek);
          setAll('#xq, [name="xq"]', weekdayStart);
          setAll('#jsxq, [name="jsxq"]', weekdayEnd);
          setAll('#jc, [name="jc"]', periodStart);
          setAll('#jc2, [name="jc2"]', periodEnd);
          setAll('#kcmc, [name="kcmc"]', courseName);
          function ensureInput(name,value){
            var el=document.getElementsByName(name)[0];
            if(!el){ el=document.createElement('input'); el.type='hidden'; el.name=name; form.appendChild(el); }
            el.value=value;
          }
          ensureInput('pageSize','1000');
          ensureInput('PageNum','1');
          form.target='fcenter';
          form.action='/tkglAction.do?method=tzkb';
          window.__legacyTimeSubmitted=false;
          var fr=document.getElementById('fcenter');
          var submitted=false;
          function submitNow(){
            if(submitted) return;
            submitted=true;
            window.__legacyTimeSubmitted=true;
            form.submit();
          }
          if(fr){
            fr.onload=function(){ submitNow(); };
            fr.src='about:blank';
            setTimeout(submitNow,400);
          }else{
            submitNow();
          }
          return 'submitted';
        })()
        """
    }

    // MARK: - 构造工具

    /// 生成 layui 表单查询脚本：表单就绪后填入筛选值，并点击页面自带查询按钮。
    private static func layuiQueryJs(
        values: [(String, String)],
        fallbackSetters: String,
        buttonFilter: String,
        readyJs: String
    ) -> String {
        let fields = values.map { "\($0.0):'\(jsQuote($0.1))'" }.joined(separator: ", ")
        return #"""
        (function(){
          var tries=0;
          function later(){ if(tries++<80) setTimeout(wait,150); else finish(false); }
          function submit(){
            try{
              if(window.layui&&window.layui.form){
                window.layui.form.val('search',{__FIELDS__});
                window.layui.form.render('select','search');
              }else{
                __FALLBACK__
              }
              var btn=document.querySelector('button[lay-filter="__BUTTON__"]');
              if(!btn){ later(); return; }
              btn.click();
            }catch(e){ later(); }
          }
          function wait(){
            var c=window.layui&&window.layui.table&&window.layui.table.cache;
            var ready=false;
            __READY__
            if((ready&&window.layui&&window.layui.form)||tries++>40){ submit(); return; }
            setTimeout(wait,100);
          }
          wait();
        })()
        """#
            .replacingOccurrences(of: "__FIELDS__", with: fields)
            .replacingOccurrences(of: "__FALLBACK__", with: fallbackSetters)
            .replacingOccurrences(of: "__BUTTON__", with: jsQuote(buttonFilter))
            .replacingOccurrences(of: "__READY__", with: readyJs)
    }

    private static func jsQuote(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    private static func jsonString(_ value: String) -> String {
        if let data = try? JSONEncoder().encode(value),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "\"\""
    }

    private static func jsObject(_ values: [(String, String)]) -> String {
        "{" + values.map { "\($0.0):\(jsonString($0.1))" }.joined(separator: ",") + "}"
    }

    /// 生成带引号的 JS / JSON 字符串字面量，供原生侧拼装注入脚本。
    static func stringLiteral(_ value: String) -> String {
        jsonString(value)
    }
}
