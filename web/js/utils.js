/* ====== Toast ====== */
function showToast(msg, type) {
  type = type || 'info';
  var el = document.createElement('div');
  el.className = 'toast toast-' + type;
  el.textContent = msg;
  document.body.appendChild(el);
  setTimeout(function() { el.classList.add('show'); }, 10);
  setTimeout(function() {
    el.classList.remove('show');
    setTimeout(function() { el.parentNode && el.parentNode.removeChild(el); }, 300);
  }, 3000);
}

/* ====== Spinner ====== */
function showSpinner(container) {
  container = container || document.getElementById('main-content');
  if (container) container.innerHTML = '<div class="spinner-wrap"><div class="spinner"></div></div>';
}

/* ====== Format Date ====== */
function formatDate(str) {
  if (!str) return '-';
  return new Date(str).toLocaleString('zh-CN', { year:'numeric', month:'2-digit', day:'2-digit', hour:'2-digit', minute:'2-digit' });
}

/* ====== Escape HTML ====== */
function escapeHtml(s) {
  if (!s) return '';
  return String(s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;').replace(/"/g,'&quot;');
}

/* ====== Render User Info in Nav ====== */
function renderNav(activeKey) {
  var user = getCurrentUser();
  var navItems = [
    { key:'home', href:'/app/home.html', icon:'🏠', label:'首页' },
    { key:'materials', href:'/app/materials.html', icon:'📚', label:'教材库' },
    { key:'templates', href:'/app/templates.html', icon:'📝', label:'模板库' },
    { key:'lesson_plans', href:'/app/lesson_plans.html', icon:'✏️', label:'我的教案' },
  ];
  if (user && user.role === 'admin') {
    navItems.push({ key:'admin', href:'/app/admin/index.html', icon:'⚙️', label:'管理后台' });
  }
  var html = '<div class="nav-logo">📚 教案平台</div><nav class="nav-menu">';
  navItems.forEach(function(item) {
    html += '<a href="' + item.href + '" class="nav-item' + (activeKey===item.key?' active':'') + '">' + item.icon + ' ' + item.label + '</a>';
  });
  html += '</nav>';
  html += '<div class="nav-user">';
  if (user) html += '<div class="nav-username">' + escapeHtml(user.username) + '</div><div class="nav-role">' + escapeHtml(user.role) + '</div>';
  html += '<button class="btn-logout" onclick="doLogout()">退出</button>';
  html += '</div>';
  var sidebar = document.getElementById('sidebar');
  if (sidebar) sidebar.innerHTML = html;
}

function doLogout() {
  localStorage.removeItem('access_token');
  localStorage.removeItem('user_info');
  window.location.href = '/app/index.html';
}

/* ====== Pagination ====== */
function renderPagination(container, current, total, onPage) {
  if (total <= 1) { container.innerHTML = ''; return; }
  var html = '<div class="pagination">';
  if (current > 1) html += '<button onclick="(' + onPage.toString() + ')(' + (current-1) + ')">上一页</button>';
  for (var i = Math.max(1,current-2); i <= Math.min(total, current+2); i++) {
    html += '<button class="' + (i===current?'active':'') + '" onclick="(' + onPage.toString() + ')(' + i + ')">' + i + '</button>';
  }
  if (current < total) html += '<button onclick="(' + onPage.toString() + ')(' + (current+1) + ')">下一页</button>';
  html += '</div>';
  container.innerHTML = html;
}
