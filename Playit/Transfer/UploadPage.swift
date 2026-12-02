import Foundation

/// The page a computer's browser opens to send files. It is filled in with
/// the app's current language each time it is served.
enum UploadPage {
    static func html() -> String {
        let language = Localizer.shared.language
        var page = template
            .replacingOccurrences(of: "{{lang}}", with: language.rawValue)
            .replacingOccurrences(of: "{{dir}}", with: language.isRightToLeft ? "rtl" : "ltr")
            .replacingOccurrences(of: "{{scriptTexts}}", with: scriptTexts())
        for (token, key) in pageTexts {
            page = page.replacingOccurrences(of: "{{" + token + "}}", with: escaped(tr(key)))
        }
        return page
    }

    /// Text in the page's markup, by placeholder.
    private static let pageTexts: [(String, String)] = [
        ("pageTitle", "Prism · 传文件到 iPhone"),
        ("connecting", "正在连接 iPhone"),
        ("headline", "电脑里的片段，轻松带过来。"),
        ("lead", "选择视频或图片，直接传入手机媒体库。支持批量上传。"),
        ("dropTitle", "把视频或图片拖到这里"),
        ("formats", "MP4、MOV、MKV、AVI、JPG、PNG、HEIC 等常见格式"),
        ("choose", "选择文件"),
        ("queueTitle", "传输列表"),
        ("noFiles", "还没有文件"),
        ("emptyQueue", "添加文件后，进度会显示在这里。"),
        ("capacity", "手机可用空间"),
        ("remember", "传输时，请记住"),
        ("step1", "电脑和手机连接同一 Wi-Fi。"),
        ("step2", "保持手机的传文件页面打开。"),
        ("step3", "完成后，打开手机媒体库查看。"),
        ("note", "上传中断时，临时文件会清理。点击重试即可重新上传；同名文件会自动保留为新副本。"),
        ("receiver", "接收设备："),
        ("footer", "请保持手机上的传文件页面打开。切换网络后地址可能变化，以手机显示为准。"),
    ]

    /// Text the page's script shows, by name. Placeholders become {0}, {1}.
    private static let scriptKeys: [(String, String)] = [
        ("closed", "连接已关闭，请使用手机上的新地址。"),
        ("connected", "已连接 iPhone"),
        ("disconnected", "连接已断开"),
        ("unreachable", "无法连接手机。请确认同一 Wi-Fi，并保持手机的传文件页面打开。"),
        ("done", "%lld / %lld 已完成"),
        ("pending", "%lld 个待接收"),
        ("noFiles", "还没有文件"),
        ("waiting", "等待上传"),
        ("uploading", "上传中"),
        ("completed", "已完成"),
        ("failed", "失败"),
        ("cancelled", "已取消"),
        ("progress", "%@ 上传进度"),
        ("savedAs", "已存入 %@"),
        ("cancelledRetry", "已取消，可重新上传。"),
        ("saving", "正在保存…"),
        ("queued", "等待前一个文件完成"),
        ("retry", "重试"),
        ("cancel", "取消"),
        ("unsupported", "暂不支持此类型，请选择视频或图片。"),
        ("emptyFile", "文件为空，无法上传。"),
        ("uploadFailed", "上传失败（%lld），请重试。"),
        ("connectionLost", "连接中断，请检查 Wi-Fi 和手机页面后重试。"),
        ("cancelledCleanup", "已取消，手机端的临时文件将清理。"),
        ("cannotStart", "无法开始上传，请确认浏览器仍可访问手机地址后重试。"),
    ]

    private static func scriptTexts() -> String {
        var texts: [String: String] = [:]
        for (name, key) in scriptKeys { texts[name] = placeholders(in: tr(key)) }
        guard let data = try? JSONSerialization.data(withJSONObject: texts, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else { return "{}" }
        // The object sits inside a <script> element.
        return json.replacingOccurrences(of: "</", with: "<\\/")
    }

    /// "%2$@ … %1$lld" or "%@ … %lld" in a translation become "{1} … {0}" or "{0} … {1}".
    private static func placeholders(in text: String) -> String {
        var result = ""
        var next = 0
        var index = text.startIndex
        while index < text.endIndex {
            guard text[index] == "%", let end = text[index...].dropFirst().firstIndex(where: { "@dfs".contains($0) }) else {
                result.append(text[index])
                index = text.index(after: index)
                continue
            }
            let specifier = text[text.index(after: index)..<end]
            if let dollar = specifier.firstIndex(of: "$"), let position = Int(specifier[..<dollar]) {
                result += "{\(position - 1)}"
            } else {
                result += "{\(next)}"
                next += 1
            }
            index = text.index(after: end)
        }
        return result
    }

    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static let template = #"""
<!doctype html>
<html lang="{{lang}}" dir="{{dir}}">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <meta name="color-scheme" content="dark">
  <title>{{pageTitle}}</title>
  <style>
    @font-face{font-family:"D-DIN";font-style:normal;font-weight:400;src:url("fonts/D-DIN.otf") format("opentype");font-display:swap}
    @font-face{font-family:"D-DIN";font-style:normal;font-weight:700;src:url("fonts/D-DIN-Bold.otf") format("opentype");font-display:swap}
    :root{color-scheme:dark;--bg:#08090c;--surface:#131519;--raised:#1f2226;--line:rgba(255,255,255,.08);--text:#f2f3f5;--muted:#abb0b6;--accent:#9ed8fa;--accent-deep:#84c3ed;--accent-soft:#122f3f;--success:#96d6b6;--danger:#ef9d93}
    *{box-sizing:border-box}body{margin:0;background:radial-gradient(80% 300px at 18% -60px,rgba(158,216,250,.10),transparent 70%),radial-gradient(60% 260px at 88% -80px,rgba(176,156,255,.06),transparent 70%),var(--bg);background-attachment:fixed;color:var(--text);font:15px/1.6 "D-DIN",-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}:lang(tr) body,:lang(vi) body,:lang(ar) body,:lang(hi) body,:lang(th) body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif}button,input{font:inherit}button{cursor:pointer}button:focus-visible,[tabindex]:focus-visible{outline:3px solid var(--accent);outline-offset:5px}button:disabled{cursor:default;opacity:.45}.wrap{max-width:1080px;margin:0 auto;padding:42px 28px 56px}header{display:flex;justify-content:space-between;align-items:center;margin-bottom:48px}.logo{font-size:38px;line-height:1;font-weight:700;letter-spacing:-1.8px;color:var(--accent);text-decoration:none}.status{display:inline-flex;align-items:center;gap:8px;padding:7px 13px;border-radius:99px;background:var(--accent-soft);color:var(--accent);font-size:12px}.dot{width:6px;height:6px;background:currentColor;border-radius:50%}.status.offline{background:var(--raised);color:var(--muted)}h1{font-size:30px;line-height:1.4;letter-spacing:-.5px;margin:0 0 8px}p{margin:0}.lead{color:var(--muted);margin-bottom:28px}.columns{display:grid;grid-template-columns:minmax(0,1fr) 260px;gap:24px}.drop{min-height:255px;border:1px dashed rgba(158,216,250,.28);border-radius:20px;background-color:var(--surface);background-image:linear-gradient(180deg,rgba(255,255,255,.035),rgba(255,255,255,0) 55%);display:flex;flex-direction:column;justify-content:center;align-items:center;text-align:center;padding:32px 20px;gap:11px;transition:border-color .15s,background .15s}.drop.dragging{border-color:var(--accent);background:var(--accent-soft)}.drop svg{width:36px;height:36px;color:var(--accent);margin-bottom:4px}.drop h2{font-size:20px;line-height:1.4;margin:0}.drop p{color:var(--muted);font-size:13px}.primary{border:0;border-radius:11px;background:linear-gradient(180deg,var(--accent),var(--accent-deep));box-shadow:inset 0 1px 0 rgba(255,255,255,.45);color:#061925;font-weight:700;padding:10px 24px;min-height:44px;margin-top:8px}.aside{border:1px solid var(--line);background-color:var(--surface);background-image:linear-gradient(180deg,rgba(255,255,255,.035),rgba(255,255,255,0) 55%);border-radius:20px;padding:23px}.eyebrow{font-size:12px;color:var(--muted)}.capacity{font-size:27px;font-weight:700;letter-spacing:-.5px;margin:4px 0 22px;font-variant-numeric:tabular-nums}.aside h2{font-size:14px;margin:0 0 12px}.steps{padding-inline-start:19px;color:var(--muted);font-size:13px;margin:0}.steps li{margin:10px 0}.aside .note{border-top:1px solid var(--line);padding-top:16px;margin-top:20px;font-size:12px;color:var(--muted)}.queueHeader{display:flex;justify-content:space-between;align-items:center;gap:12px;margin:32px 0 14px}.queueHeader h2{font-size:16px;margin:0}.queueSummary{font-size:12px;color:var(--muted)}.empty{padding:25px;border:1px solid var(--line);border-radius:14px;color:var(--muted);font-size:13px;text-align:center}.queue{display:flex;flex-direction:column;gap:10px}.file{background-color:var(--surface);background-image:linear-gradient(180deg,rgba(255,255,255,.035),rgba(255,255,255,0) 55%);border:1px solid var(--line);border-radius:14px;padding:15px 16px}.fileTop{display:flex;align-items:flex-start;gap:12px}.fileIcon{font-size:20px;color:var(--muted);line-height:24px}.fileDetails{flex:1;min-width:0}.fileName{font-size:14px;font-weight:700;overflow-wrap:anywhere;line-height:1.6}.fileMeta{color:var(--muted);font-size:12px;margin-top:3px;font-variant-numeric:tabular-nums}.fileState{font-size:12px;color:var(--accent);white-space:nowrap;padding-top:2px}.file.completed .fileState{color:var(--success)}.file.failed .fileState,.file.failed .fileMeta{color:var(--danger)}.file.cancelled .fileState{color:var(--muted)}.fileActions{display:flex;gap:8px;align-items:center;margin-inline-start:6px}.secondary{border:1px solid var(--line);border-radius:8px;min-height:36px;background:var(--raised);color:var(--text);padding:5px 10px;font-size:12px}.cancel{background:transparent;color:var(--muted)}progress{appearance:none;-webkit-appearance:none;display:block;width:100%;height:4px;border:0;border-radius:4px;overflow:hidden;margin:12px 0 0;background:var(--raised)}progress::-webkit-progress-bar{background:var(--raised)}progress::-webkit-progress-value{background:var(--accent)}progress::-moz-progress-bar{background:var(--accent)}.file.failed progress::-webkit-progress-value{background:var(--danger)}.banner{display:none;margin:0 0 18px;padding:12px 15px;border-radius:12px;background:rgba(239,157,147,.12);color:var(--danger);font-size:13px}.banner.visible{display:block}.footer{font-size:12px;color:var(--muted);margin-top:32px}.host{font-variant-numeric:tabular-nums;overflow-wrap:anywhere}a{color:var(--accent)}
    .capacity,.fileMeta,.queueSummary,.host{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;font-variant-numeric:tabular-nums}
    @media(max-width:760px){.wrap{padding:28px 18px}header{margin-bottom:34px}.logo{font-size:33px}h1{font-size:25px}.columns{grid-template-columns:1fr}.aside{display:none}.drop{min-height:235px}.fileTop{gap:8px}.fileIcon{display:none}.fileActions{margin-inline-start:0}.fileTop{flex-wrap:wrap}.fileState{margin-inline-start:auto}.fileActions{width:100%;justify-content:flex-end;margin-top:4px}.fileName{font-size:14px}}
    @media(prefers-reduced-motion:reduce){*{transition:none!important}}
  </style>
</head>
<body>
  <main class="wrap">
    <header><span class="logo">Prism</span><span class="status offline" id="connection"><span class="dot"></span><span id="connectionLabel">{{connecting}}</span></span></header>
    <h1>{{headline}}</h1>
    <p class="lead">{{lead}}</p>
    <div id="banner" class="banner" role="status"></div>
    <div class="columns">
      <section>
        <div class="drop" id="drop">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="3" width="18" height="12" rx="2"/><path d="M8 21h8m-4-6v6M8 9l4-4 4 4m-4-4v7"/></svg>
          <h2>{{dropTitle}}</h2>
          <p>{{formats}}</p>
          <button type="button" class="primary" id="choose">{{choose}}</button>
          <input id="picker" type="file" multiple hidden accept="video/*,image/*,.mkv,.avi,.webm,.ts,.mts,.m2ts,.mpg,.mpeg,.wmv,.flv,.3gp,.heic,.heif,.webp,.tiff,.bmp">
        </div>
        <div class="queueHeader"><h2>{{queueTitle}}</h2><span id="summary" class="queueSummary" aria-live="polite">{{noFiles}}</span></div>
        <p id="empty" class="empty">{{emptyQueue}}</p>
        <div id="queue" class="queue"></div>
      </section>
      <aside class="aside">
        <p class="eyebrow">{{capacity}}</p><p class="capacity" id="capacity">—</p>
        <h2>{{remember}}</h2>
        <ol class="steps"><li>{{step1}}</li><li>{{step2}}</li><li>{{step3}}</li></ol>
        <p class="note">{{note}}</p>
      </aside>
    </div>
    <p class="footer">{{receiver}}<span id="host" class="host"></span><br>{{footer}}</p>
  </main>
  <script>
    (() => {
      'use strict';
      const root = location.pathname.endsWith('/') ? location.pathname : location.pathname + '/';
      const $ = id => document.getElementById(id);
      const T = {{scriptTexts}};
      const fmt = (text, ...values) => text.replace(/\{(\d+)\}/g, (match, index) => String(values[Number(index)]));
      const jobs = [];
      const allowed = new Set('mp4 mov m4v mkv avi webm ts mts m2ts mpg mpeg wmv flv 3gp jpg jpeg png heic heif gif webp tif tiff bmp'.split(' '));
      let active = null;
      let polling = false;
      $('host').textContent = location.host;
      function bytes(value) {
        const number = Number(value);
        if (!Number.isFinite(number) || number < 0) return '—';
        if (number < 1024) return number + ' B';
        const units = ['KB', 'MB', 'GB', 'TB'];
        let amount = number / 1024, index = 0;
        while (amount >= 1024 && index < units.length - 1) { amount /= 1024; index++; }
        return amount.toFixed(amount >= 100 ? 0 : 1) + ' ' + units[index];
      }
      function banner(message) {
        $('banner').textContent = message || '';
        $('banner').classList.toggle('visible', Boolean(message));
      }
      async function status() {
        if (polling) return;
        polling = true;
        try {
          const response = await fetch(root + 'status', { cache: 'no-store', signal: AbortSignal.timeout(8000) });
          const result = await response.json();
          if (!response.ok) throw new Error(result.message || T.closed);
          $('capacity').textContent = bytes(result.freeBytes);
          $('connection').classList.remove('offline');
          $('connectionLabel').textContent = T.connected;
          if (!active) banner('');
        } catch (error) {
          $('connection').classList.add('offline');
          $('connectionLabel').textContent = T.disconnected;
          banner(error.message === 'Failed to fetch' ? T.unreachable : error.message);
        } finally { polling = false; }
      }
      function summary() {
        const done = jobs.filter(job => job.state === 'completed').length;
        const pending = jobs.filter(job => job.state === 'waiting' || job.state === 'uploading').length;
        $('summary').textContent = jobs.length ? fmt(T.done, done, jobs.length) + (pending ? ' · ' + fmt(T.pending, pending) : '') : T.noFiles;
        $('empty').hidden = jobs.length > 0;
      }
      function render(job) {
        job.row.className = 'file ' + job.state;
        const statusText = { waiting: T.waiting, uploading: T.uploading, completed: T.completed, failed: T.failed, cancelled: T.cancelled };
        job.stateLabel.textContent = statusText[job.state];
        job.progress.value = job.file.size ? job.loaded / job.file.size : 0;
        job.progress.setAttribute('aria-label', fmt(T.progress, job.file.name));
        if (job.state === 'completed') {
          job.meta.textContent = bytes(job.file.size) + ' · ' + fmt(T.savedAs, job.savedAs || job.file.name);
        } else if (job.state === 'failed' || job.state === 'cancelled') {
          job.meta.textContent = job.error || T.cancelledRetry;
        } else if (job.state === 'uploading') {
          const percent = Math.min(100, Math.floor(job.loaded / job.file.size * 100));
          job.meta.textContent = bytes(job.loaded) + ' / ' + bytes(job.file.size) + ' · ' + (percent === 100 ? T.saving : percent + '%');
        } else { job.meta.textContent = bytes(job.file.size) + ' · ' + T.queued; }
        job.retry.hidden = !['failed', 'cancelled'].includes(job.state);
        job.cancel.hidden = !['waiting', 'uploading'].includes(job.state);
        summary();
      }
      function makeJob(file) {
        const job = { file, state: 'waiting', loaded: 0, xhr: null, error: null, savedAs: null };
        job.row = document.createElement('article');
        const top = document.createElement('div'); top.className = 'fileTop';
        const details = document.createElement('div'); details.className = 'fileDetails';
        const name = document.createElement('p'); name.className = 'fileName'; name.textContent = file.name;
        job.meta = document.createElement('p'); job.meta.className = 'fileMeta';
        details.append(name, job.meta);
        job.stateLabel = document.createElement('span'); job.stateLabel.className = 'fileState';
        const actions = document.createElement('div'); actions.className = 'fileActions';
        job.retry = document.createElement('button'); job.retry.type = 'button'; job.retry.className = 'secondary'; job.retry.textContent = T.retry;
        job.cancel = document.createElement('button'); job.cancel.type = 'button'; job.cancel.className = 'secondary cancel'; job.cancel.textContent = T.cancel;
        job.retry.addEventListener('click', () => { job.state = 'waiting'; job.loaded = 0; job.error = null; render(job); drain(); });
        job.cancel.addEventListener('click', () => {
          if (job.xhr) job.xhr.abort();
          else { job.state = 'cancelled'; job.error = T.cancelledRetry; render(job); }
        });
        actions.append(job.retry, job.cancel); top.append(details, job.stateLabel, actions);
        job.progress = document.createElement('progress'); job.progress.max = 1; job.progress.value = 0;
        job.row.append(top, job.progress); $('queue').appendChild(job.row);
        const extension = file.name.split('.').pop().toLowerCase();
        if (!allowed.has(extension)) { job.state = 'failed'; job.error = T.unsupported; job.retry.disabled = true; }
        if (file.size === 0) { job.state = 'failed'; job.error = T.emptyFile; job.retry.disabled = true; }
        return job;
      }
      function enqueue(files) {
        Array.from(files).forEach(file => { const job = makeJob(file); jobs.push(job); render(job); });
        drain();
      }
      function drain() {
        if (active) return;
        const job = jobs.find(item => item.state === 'waiting');
        if (!job) { status(); return; }
        active = job; job.state = 'uploading'; job.loaded = 0;
        const xhr = new XMLHttpRequest(); job.xhr = xhr;
        xhr.open('POST', root + 'upload?name=' + encodeURIComponent(job.file.name));
        xhr.setRequestHeader('Content-Type', 'application/octet-stream');
        xhr.setRequestHeader('X-Playit-Upload', '1');
        xhr.upload.addEventListener('progress', event => { if (event.lengthComputable) { job.loaded = event.loaded; render(job); } });
        let settled = false;
        function finish(state, message, result) {
          if (settled) return; settled = true;
          job.state = state; job.error = message || null; job.xhr = null;
          if (state === 'completed') { job.loaded = job.file.size; job.savedAs = result && result.filename; }
          active = null; render(job); drain();
        }
        xhr.addEventListener('load', () => {
          let result = {}; try { result = JSON.parse(xhr.responseText); } catch (_) {}
          if (xhr.status === 201) finish('completed', null, result);
          else finish('failed', result.message || fmt(T.uploadFailed, xhr.status));
        });
        xhr.addEventListener('error', () => finish('failed', T.connectionLost));
        xhr.addEventListener('abort', () => finish('cancelled', T.cancelledCleanup));
        render(job);
        try { xhr.send(job.file); }
        catch (_) { finish('failed', T.cannotStart); }
      }
      $('choose').addEventListener('click', event => { event.stopPropagation(); $('picker').click(); });
      $('drop').addEventListener('click', event => { if (event.target !== $('choose')) $('picker').click(); });
      $('drop').addEventListener('keydown', event => {
        if (event.target !== $('drop')) return;
        if (event.key === 'Enter' || event.key === ' ') { event.preventDefault(); $('picker').click(); }
      });
      $('picker').addEventListener('change', () => { enqueue($('picker').files); $('picker').value = ''; });
      document.addEventListener('dragover', event => event.preventDefault());
      document.addEventListener('drop', event => event.preventDefault());
      $('drop').addEventListener('dragover', event => { event.preventDefault(); $('drop').classList.add('dragging'); });
      $('drop').addEventListener('dragleave', () => $('drop').classList.remove('dragging'));
      $('drop').addEventListener('drop', event => { event.preventDefault(); $('drop').classList.remove('dragging'); enqueue(event.dataTransfer.files); });
      window.addEventListener('beforeunload', event => { if (active) { event.preventDefault(); event.returnValue = ''; } });
      status(); setInterval(status, 10000);
    })();
  </script>
</body>
</html>
"""#
}
