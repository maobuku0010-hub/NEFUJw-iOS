import Foundation

/// 网页版教务系统的视口修正。
///
/// 教务系统部分页面没有声明 viewport，在手机上会以 980px 桌面宽度渲染并被整体缩小。
/// 在页面加载结束后补上设备宽度 viewport，让浏览器按设备宽度重新排版；
/// 已有 viewport 的页面（例如首页）保持其原有设置。
enum WebLayout {
    static let fitScript = #"""
    (function(){
      try{
        if(window.top!==window) return;
        if(document.querySelector('.select-class')) return;
        if(document.querySelector('meta[name="viewport"]')) return;

        var meta=document.createElement('meta');
        meta.name='viewport';
        meta.content='width=device-width, initial-scale=1.0, maximum-scale=5.0, user-scalable=yes';
        (document.head||document.documentElement).appendChild(meta);
      }catch(e){}
    })()
    """#
}
