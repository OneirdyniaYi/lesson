/**
 * api.js - API 封装（传统全局变量方式）
 */

var API_BASE = '/api/v1';

function getToken() {
  return localStorage.getItem('access_token');
}

function setToken(t) {
  localStorage.setItem('access_token', t);
}

function clearAuth() {
  localStorage.removeItem('access_token');
  localStorage.removeItem('user_info');
}

async function apiFetch(path, options) {
  options = options || {};
  var headers = options.headers || {};
  var token = getToken();
  if (token) headers['Authorization'] = 'Bearer ' + token;

  // 标记是否跳过 401 自动跳转（登录接口本身不应触发跳转）
  var skipAuthRedirect = options._skipAuthRedirect || false;
  delete options._skipAuthRedirect;

  if (options.json) {
    headers['Content-Type'] = 'application/json';
    options.body = JSON.stringify(options.json);
    delete options.json;
  }

  headers['Accept'] = 'application/json';
  options.headers = headers;

  var url = API_BASE + path;
  var res = await fetch(url, options);

  if (res.status === 401) {
    // 登录接口返回 401 = 密码错误，应抛出错误而非跳转
    if (skipAuthRedirect) {
      var errData = await res.json().catch(function() { return {}; });
      throw new Error(errData.detail || '用户名或密码错误');
    }
    clearAuth();
    window.location.href = '/app/index.html';
    return null;
  }

  if (res.status === 204) return null;

  var ct = res.headers.get('content-type') || '';
  if (ct.indexOf('application/json') !== -1) {
    var data = await res.json();
    if (!res.ok) throw new Error(data.detail || JSON.stringify(data));
    return data;
  }

  if (!res.ok) throw new Error('HTTP ' + res.status);
  return res;
}

/* ====== Auth ====== */
var API = {
  login: function(username, password) {
    var form = new URLSearchParams();
    form.append('username', username);
    form.append('password', password);
    return apiFetch('/auth/login', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: form,
      _skipAuthRedirect: true   // 登录失败不跳转，由调用方处理错误提示
    });
  },
  register: function(email, username, password) {
    return apiFetch('/auth/register', { method: 'POST', json: { email: email, username: username, password: password } });
  },
  me: function() {
    return apiFetch('/auth/me');
  },

  /* ====== Materials ====== */
  getMaterials: function(page, search, subject) {
    var q = '?page=' + (page||1) + '&page_size=12';
    if (search) q += '&search=' + encodeURIComponent(search);
    if (subject) q += '&subject=' + encodeURIComponent(subject);
    return apiFetch('/materials' + q);
  },
  getMaterial: function(id) {
    return apiFetch('/materials/' + id);
  },
  deleteMaterial: function(id) {
    return apiFetch('/materials/' + id, { method: 'DELETE' });
  },
  deleteAllMaterials: function() {
    return apiFetch('/materials/all', { method: 'DELETE' });
  },
  getCourseTree: function(siteConfigId) {
    return apiFetch('/materials/tree?site_config_id=' + siteConfigId);
  },
  getMaterialRawJson: function(id) {
    return apiFetch('/materials/' + id + '/raw-json');
  },

  /* ====== Templates ====== */
  getTemplates: function(page, search) {
    var q = '?page=' + (page||1) + '&page_size=12';
    if (search) q += '&search=' + encodeURIComponent(search);
    return apiFetch('/templates' + q);
  },
  getTemplate: function(id) {
    return apiFetch('/templates/' + id);
  },
  deleteTemplate: function(id) {
    return apiFetch('/templates/' + id, { method: 'DELETE' });
  },
  deleteAllTemplates: function() {
    return apiFetch('/templates/all', { method: 'DELETE' });
  },
  createTemplate: function(data) {
    return apiFetch('/templates', { method: 'POST', json: data });
  },
  uploadTemplate: function(formData) {
    var token = getToken();
    return fetch(API_BASE + '/templates/upload', {
      method: 'POST',
      headers: { 'Authorization': 'Bearer ' + token },
      body: formData
    }).then(function(res) {
      if (!res.ok) return res.json().then(function(d) {
        var msg = d.detail;
        if (typeof msg === 'object') {
          // FastAPI validation error: detail is array of {loc, msg, type}
          if (Array.isArray(msg)) {
            msg = msg.map(function(e) { return e.msg || JSON.stringify(e); }).join('; ');
          } else {
            msg = JSON.stringify(msg);
          }
        }
        throw new Error(msg || 'Upload failed');
      });
      return res.json();
    });
  },
  updateTemplate: function(id, data) {
    return apiFetch('/templates/' + id, { method: 'PUT', json: data });
  },

  /* ====== Lesson Plans ====== */
  getLessonPlans: function(page) {
    return apiFetch('/lesson-plans?page=' + (page||1) + '&page_size=20');
  },
  getLessonPlan: function(id) {
    return apiFetch('/lesson-plans/' + id);
  },
  createLessonPlan: function(data) {
    return apiFetch('/lesson-plans', { method: 'POST', json: data });
  },
  updateLessonPlan: function(id, data) {
    return apiFetch('/lesson-plans/' + id, { method: 'PUT', json: data });
  },
  deleteLessonPlan: function(id) {
    return apiFetch('/lesson-plans/' + id, { method: 'DELETE' });
  },
  adminGetAllLessonPlans: function(page, search) {
    var q = '?page=' + (page||1) + '&page_size=20';
    if (search) q += '&search=' + encodeURIComponent(search);
    return apiFetch('/lesson-plans/admin/all' + q);
  },
  exportLessonPlan: function(id, format) {
    var token = getToken();
    var url = API_BASE + '/export/' + id + '?format=' + format;
    // 用 <a> 标签触发下载，带 token
    fetch(url, { headers: { 'Authorization': 'Bearer ' + token } })
      .then(function(r) { return r.blob(); })
      .then(function(blob) {
        var a = document.createElement('a');
        a.href = URL.createObjectURL(blob);
        a.download = 'lesson_plan_' + id + '.' + format;
        a.click();
      }).catch(function(e) { showToast('导出失败: ' + e.message, 'error'); });
  },

  /* ====== Admin ====== */
  getUsers: function(page) {
    return apiFetch('/users?page=' + (page||1) + '&page_size=20');
  },
  getSiteConfigs: function() {
    return apiFetch('/site-configs');
  },
  createSiteConfig: function(data) {
    return apiFetch('/site-configs', { method: 'POST', json: data });
  },
  getCrawlerJobs: function() {
    return apiFetch('/crawler/jobs');
  },
  startCrawler: function(configId) {
    return apiFetch('/crawler/start?site_config_id=' + configId, { method: 'POST' });
  }
};

/* ====== Auth Guard ====== */
function requireAuth() {
  if (!getToken()) {
    window.location.href = '/app/index.html';
    return false;
  }
  return true;
}

function requireAdmin() {
  if (!requireAuth()) return false;
  var u = JSON.parse(localStorage.getItem('user_info') || 'null');
  if (!u || u.role !== 'admin') {
    window.location.href = '/app/home.html';
    return false;
  }
  return true;
}

function getCurrentUser() {
  return JSON.parse(localStorage.getItem('user_info') || 'null');
}
