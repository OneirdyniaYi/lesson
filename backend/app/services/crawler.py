"""
crawler.py — 双模式爬虫服务
=============================
支持两种爬虫模式：

  1. **Pointhouse API 模式**（`_platform == "pointhouse"`）
     直接调用 pointhouse.cn 的 REST API，无需 Playwright。
     速度快、稳定、不受页面渲染影响。

  2. **通用 Playwright 模式**（无 `_platform` 字段，向下兼容）
     使用 Headless Chromium 模拟浏览器抓取任意网页。
     支持登录、反爬、自适应内容提取、媒体下载。

SiteConfig.selectors 新格式（pointhouse 专用）：
{
  "_platform": "pointhouse",
  "_api_base": "https://www.pointhouse.cn",
  "_login": {
    "url": "https://www.pointhouse.cn/login",
    "username": "手机号",
    "password": "密码",
    "wait_after": 4
  }
}

当 _platform 不存在时，走原有 Playwright 逻辑（selectors 格式不变）。
"""
import asyncio
import json
import logging
import random
import re
from datetime import datetime
from typing import Optional, Dict, Any, List, Tuple
from urllib.parse import urljoin, urlparse
from sqlalchemy.orm import Session

logger = logging.getLogger(__name__)

from app.models.site_config import SiteConfig
from app.models.material import Material
from app.schemas.site_config import SiteConfigTestResult

# ── 反爬：User-Agent 池 ────────────────────────────────────────────────────────
_UA_POOL = [
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/121.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:123.0) Gecko/20100101 Firefox/123.0",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_3_1) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.3 Safari/605.1.15",
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
]

_STEALTH_SCRIPTS = """
Object.defineProperty(navigator, 'webdriver', { get: () => undefined });
Object.defineProperty(navigator, 'plugins', { get: () => [1,2,3,4,5] });
Object.defineProperty(navigator, 'languages', { get: () => ['zh-CN', 'zh', 'en'] });
window.chrome = { runtime: {} };
"""

# 媒体文件大小限制：50MB
_MAX_MEDIA_SIZE = 50 * 1024 * 1024


def _random_delay(min_s=1.0, max_s=3.0):
    return random.uniform(min_s, max_s)


def _get_file_type(content_type: str) -> str:
    """根据 Content-Type 判断文件类型"""
    if not content_type:
        return "other"
    ct = content_type.lower().split(";")[0].strip()
    if ct.startswith("image/"):
        return "image"
    elif ct.startswith("audio/"):
        return "audio"
    elif ct.startswith("video/"):
        return "video"
    return "other"


def _extract_filename_from_url(url: str) -> str:
    """从 URL 中提取文件名"""
    path = urlparse(url).path
    filename = path.rstrip("/").split("/")[-1]
    filename = filename.split("?")[0]
    return filename or "media"


def _is_same_domain(url: str, base_url: str) -> bool:
    """判断 url 是否与 base_url 同域"""
    try:
        url_host = urlparse(url).netloc
        base_host = urlparse(base_url).netloc
        return url_host == base_host
    except Exception:
        return False


# ═══════════════════════════════════════════════════════════════════════════════
# ██  POINTHOUSE API 爬虫  ██
# ═══════════════════════════════════════════════════════════════════════════════

async def _pointhouse_login(api_base: str, username: str, password: str) -> str:
    """
    调用 POST /api/users/login 获取 JWT token。
    每次爬取开始时重新登录，不缓存 token（有效期短）。
    """
    import httpx
    async with httpx.AsyncClient(timeout=30, follow_redirects=True) as client:
        r = await client.post(
            f"{api_base}/api/users/login",
            json={"phone": username, "password": password},
            headers={"Content-Type": "application/json"},
        )
        r.raise_for_status()
        data = r.json()
        token = data.get("token")
        if not token:
            raise RuntimeError(f"登录失败，响应中无 token: {json.dumps(data, ensure_ascii=False)[:200]}")
        logger.info(f"[Pointhouse] 登录成功，user={data.get('user', {}).get('name', '?')}")
        return token


def _extract_course_id(base_url: str) -> int:
    """
    从 URL 中提取 course_id。
    例：https://www.pointhouse.cn/courses/221 → 221
    """
    m = re.search(r"/courses/(\d+)", base_url)
    if not m:
        raise ValueError(f"无法从 base_url 中提取 course_id: {base_url}")
    return int(m.group(1))


def _collect_tasks_dfs(contents: list) -> list:
    """
    深度优先遍历课程目录，收集所有 task。
    返回列表，每个元素：
    {
      "id": task_id,
      "type": "exercise"/"passage",
      "name": task_name,
      "chapter": unit 级别名称（level=1）,
      "section": 二级名称（level=2）,
      "subsection": 三级名称（level=3）,
      "content_id": 所属目录节点 id（用于 /api/user/course-contents/{id}）,
    }
    """
    result = []
    
    def dfs(items, level_names: dict):
        for item in (items if isinstance(items, list) else [item]):
            level = item.get("level", 0)
            content_id = item.get("id")  # course-content node id
            current_names = {**level_names, level: item.get("name", "")}
            
            # 收集本节点的 tasks
            for t in item.get("tasks", []):
                result.append({
                    "id": t["id"],
                    "type": t.get("type", "exercise"),
                    "name": t.get("name", ""),
                    "chapter": current_names.get(1, ""),
                    "section": current_names.get(2, ""),
                    "subsection": current_names.get(3, ""),
                    "content_id": content_id,
                })
            
            # 递归处理子节点
            for child in item.get("children", []):
                dfs([child], current_names)
    
    dfs(contents, {})
    return result


def _safe_str(val) -> str:
    """
    Safely convert an API response value to a string.
    Handles dict, list, int, float, None, etc.
    """
    if val is None:
        return ""
    if isinstance(val, str):
        return val
    if isinstance(val, dict):
        # Try common text fields inside dict wrappers
        for key in ("text", "content", "value", "html", "name", "title"):
            if key in val and isinstance(val[key], str):
                return val[key]
        # Fallback: JSON dump
        try:
            return json.dumps(val, ensure_ascii=False)
        except Exception:
            return str(val)
    if isinstance(val, list):
        # Join list items as strings
        return "\n".join(_safe_str(item) for item in val)
    return str(val)


def _clean_html_marks(html) -> str:
    """
    清理 pointhouse 特有的标记格式，保留可读内容。

    处理的格式：
    - <!--a=1--> 等 HTML 注释
    - {word|lemma}{/ipa/|pos|def} 词汇注释格式 → 保留主词
    - {||中文注释} 纯注释块 → 删除
    - `句子.[数字]` 句子编号格式 → 去掉编号
    """
    if not html:
        return ""
    # Ensure html is a string — API may return dict/list/int
    if not isinstance(html, str):
        html = _safe_str(html)
    # Step 1: 移除 HTML 注释，如 <!--a=1-->
    html = re.sub(r'<!--.*?-->', '', html, flags=re.DOTALL)
    # Step 2: 处理词汇标注 {word|lemma|...} → 保留 | 前的第一个词
    # 例：{gestures|gesture} → gestures，{||面对} → ""（空）
    html = re.sub(r'\{([^{}]*)\}', lambda m: m.group(1).split('|')[0], html)
    # Step 3: 清理剩余的 IPA 音标 /ˈxxx/（Unicode 音标字符开头）
    html = re.sub(r'/[ˈˌ][^/,.\s<>]*/', '', html)
    # Step 4: 处理 `句子.[数字]` 格式（句子编号）→ 还原为普通句子
    html = re.sub(r'`([^`]+?)\.\[(\d+)\]`', r'\1.', html)
    html = re.sub(r'`([^`]+?)`', r'\1', html)
    # Step 5: 清理多余空格
    html = re.sub(r'  +', ' ', html)
    return html.strip()


def _parse_paragraph(para: dict) -> str:
    """
    解析 passage 的 paragraph 对象，返回 HTML 字符串。
    paragraph 结构：{"text": "<p>...</p>", ...}
    """
    text = para.get("text", "")
    return _clean_html_marks(text)


def _render_task_to_html(task_data: dict) -> str:
    """
    将 /api/course-tasks/{id} 返回的 task 数据渲染为 HTML。
    
    支持的内容类型及对应字段：
    - passage 类型：paragraphs（段落列表）、title/titleCn、author/authorCn、
                   subTitle/subTitleCn、audioUrl
    - exercise 类型：notes（经典语录/说明性内容）、transcript（剧本/台词）、
                    videoUrl（视频）、audioUrl（音频）、mainTitle（题目标题）
    
    media URL 先保留原始 URL，后续由 _download_and_replace_media 替换为本地路径。
    """
    task_type = task_data.get("type", "exercise")
    parts = []
    
    # DEBUG: log all top-level keys in task_data so we can identify missing fields
    logger.info(
        f"[Pointhouse] _render_task_to_html: task_id={task_data.get('id')}, "
        f"type={task_type}, keys={sorted(task_data.keys())}"
    )
    
    # ── 标题区 ──────────────────────────────────────────────────────────────────
    title = _safe_str(task_data.get("title") or task_data.get("mainTitle") or task_data.get("name", ""))
    title_cn = _safe_str(task_data.get("titleCn", ""))
    sub_title = _safe_str(task_data.get("subTitle", ""))
    sub_title_cn = _safe_str(task_data.get("subTitleCn", ""))
    author = _safe_str(task_data.get("author", ""))
    author_cn = _safe_str(task_data.get("authorCn", ""))

    # If top-level mainTitle is empty, try to get it from the first question
    questions_list = task_data.get("questions") or []
    if not task_data.get("mainTitle") and isinstance(questions_list, list) and questions_list:
        first_q = questions_list[0] if isinstance(questions_list[0], dict) else {}
        if first_q.get("mainTitle") and not title:
            title = _safe_str(first_q["mainTitle"])
        if first_q.get("subTitle") and not sub_title:
            sub_title = _safe_str(first_q["subTitle"])
    
    if title or title_cn:
        header_parts = []
        if title:
            header_parts.append(f'<h2 class="task-title">{title}</h2>')
        if title_cn:
            header_parts.append(f'<p class="task-title-cn">{title_cn}</p>')
        if sub_title:
            cleaned_sub = _clean_html_marks(sub_title)
            header_parts.append(f'<p class="task-subtitle">{cleaned_sub}</p>')
        if sub_title_cn:
            header_parts.append(f'<p class="task-subtitle-cn">{sub_title_cn}</p>')
        if author or author_cn:
            author_text = author or ""
            if author_cn:
                author_text += f" / {author_cn}"
            header_parts.append(f'<p class="task-author">—— {author_text}</p>')
        parts.append('<div class="task-header">' + "\n".join(header_parts) + "</div>")
    
    # ── 音频区 ──────────────────────────────────────────────────────────────────
    audio_url = _safe_str(task_data.get("audioUrl", ""))
    if audio_url:
        parts.append(
            f'<div class="audio-block">'
            f'<audio controls src="{audio_url}">'
            f'<source src="{audio_url}" type="audio/mpeg">'
            f'Your browser does not support the audio element.'
            f'</audio></div>'
        )
    
    # ── 视频区 ──────────────────────────────────────────────────────────────────
    video_url = _safe_str(task_data.get("videoUrl", ""))
    if video_url:
        parts.append(
            f'<div class="video-block">'
            f'<video controls src="{video_url}">'
            f'<source src="{video_url}" type="video/mp4">'
            f'Your browser does not support the video element.'
            f'</video></div>'
        )
    
    # ── passage 类型：段落内容 ───────────────────────────────────────────────────
    paragraphs = task_data.get("paragraphs", [])
    if task_type == "passage" and paragraphs:
        para_html_list = []
        for para in paragraphs:
            para_html = _parse_paragraph(para)
            if para_html:
                para_html_list.append(para_html)
        if para_html_list:
            parts.append(
                '<div class="passage-block">'
                + "\n".join(para_html_list)
                + "</div>"
            )
    
    # ── notes 区（经典语录、说明文字等）────────────────────────────────────────
    notes = task_data.get("notes")
    if notes:
        cleaned_notes = _clean_html_marks(notes)
        if cleaned_notes.strip():
            notes_title = _safe_str(task_data.get("notesTitle") or "")
            title_html = f'<h4 class="notes-title">{notes_title}</h4>' if notes_title else ""
            parts.append(
                f'<div class="saying-block">'
                f'{title_html}'
                f'{cleaned_notes}'
                f'</div>'
            )
    
    # ── transcript 区 ─────────────────────────────────────────────────────────
    # NOTE: The original Pointhouse website does NOT render transcript content
    # in the course-material view (it only shows an empty "Transcript" label).
    # To match the original site, we skip transcript rendering entirely.
    
    # ── exercises 区（练习题 / Questions for Discussion）─────────────────────
    # Pointhouse API may use different field names for exercises/questions
    exercises = (
        task_data.get("exercises")
        or task_data.get("questions")
        or task_data.get("courseTaskExercises")
        or task_data.get("items")
        or []
    )
    # Sometimes exercises are nested under a wrapper object
    if isinstance(exercises, dict):
        exercises = exercises.get("items") or exercises.get("list") or []
    if exercises:
        logger.info(
            f"[Pointhouse] task {task_data.get('id')}: found {len(exercises)} exercises, "
            f"first exercise keys={sorted(exercises[0].keys()) if exercises and isinstance(exercises[0], dict) else 'N/A'}"
        )
        ex_parts = []
        # 如果有 questionTitle，用它做标题；否则看 exercises 数量决定
        q_title = task_data.get("questionTitle", "")
        if q_title:
            ex_parts.append(f'<h4 class="question-title">{_clean_html_marks(q_title)}</h4>')

        # Track last seen mainTitle to group questions under sections
        last_main_title = None

        for i, ex in enumerate(exercises):
            if not isinstance(ex, dict):
                ex_parts.append(f'<p>{ex}</p>')
                continue

            # ── Handle rich question structure (mainTitle / subTitle / body.choices) ──
            q_main_title = _safe_str(ex.get("mainTitle") or "")
            q_sub_title = _safe_str(ex.get("subTitle") or "")
            q_type = _safe_str(ex.get("type") or "")
            q_body = ex.get("body") if isinstance(ex.get("body"), dict) else {}
            q_choices = q_body.get("choices") or []

            # Show mainTitle as a section heading if it changes
            if q_main_title and q_main_title != last_main_title:
                ex_parts.append(
                    f'<h3 class="question-main-title" style="margin-top:20px;font-weight:700;">'
                    f'{_clean_html_marks(q_main_title)}</h3>'
                )
                last_main_title = q_main_title

            # Show subTitle as instruction text
            if q_sub_title:
                cleaned_sub = _clean_html_marks(q_sub_title)
                ex_parts.append(
                    f'<p class="question-subtitle" style="font-weight:600;font-style:italic;margin-bottom:12px;">'
                    f'{cleaned_sub}</p>'
                )

            # Question title/content (may contain HTML like <p>)
            ex_content = _safe_str(ex.get("content") or ex.get("title") or ex.get("stem") or "")
            ex_content = _clean_html_marks(ex_content)
            placeholder = _safe_str(ex.get("placeholder") or ex.get("hint") or "")

            # Reference answer may live under various field names
            # NOTE: In Pointhouse API, the actual reference answer is often in
            # the "analysis" field (not "answer" which is usually null).
            answer_obj = ex.get("answer")
            ref_answer = ""
            if isinstance(answer_obj, dict):
                ref_answer = _safe_str(answer_obj.get("value") or answer_obj.get("text") or "")
            elif isinstance(answer_obj, str):
                ref_answer = answer_obj
            if not ref_answer:
                ref_answer = _safe_str(
                    ex.get("referenceAnswer")
                    or ex.get("reference_answer")
                    or ex.get("analysis")
                    or ex.get("defaultAnswer")
                    or ex.get("default_answer")
                    or ex.get("sampleAnswer")
                    or ex.get("sample_answer")
                    or ex.get("modelAnswer")
                    or ex.get("model_answer")
                    or ""
                )
            ref_answer = _clean_html_marks(ref_answer)

            ex_html = f'<div class="exercise-item" data-index="{i+1}">'
            if ex_content:
                ex_html += f'<p class="exercise-question">{ex_content}</p>'

            # Render choices for single_choice / multiple_choice types
            if q_choices and isinstance(q_choices, list):
                choice_letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
                ex_html += '<div class="choices-block" style="margin:8px 0 12px 16px;">'
                for ci, choice in enumerate(q_choices):
                    letter = choice_letters[ci] if ci < len(choice_letters) else str(ci + 1)
                    choice_text = _safe_str(choice) if isinstance(choice, str) else _safe_str(choice.get("text", "")) if isinstance(choice, dict) else str(choice)
                    choice_text = _clean_html_marks(choice_text)
                    ex_html += (
                        f'<div class="choice-item" style="padding:4px 0;display:flex;align-items:baseline;gap:8px;">'
                        f'<span style="font-weight:500;min-width:24px;">{letter}.</span>'
                        f'<span>{choice_text}</span>'
                        f'</div>'
                    )
                ex_html += '</div>'

            if placeholder:
                ex_html += f'<p class="exercise-placeholder"><em>{placeholder}</em></p>'
            if ref_answer:
                ex_html += (
                    f'<blockquote class="exercise-answer">{ref_answer}</blockquote>'
                )
            ex_html += '</div>'
            ex_parts.append(ex_html)
        if ex_parts:
            parts.append(
                '<div class="exercises-block">'
                + "\n".join(ex_parts)
                + "</div>"
            )

    # ── question/exercise 区（题目 — 旧 defaultValues 格式兼容）────────────────
    question_title = _safe_str(task_data.get("questionTitle") or task_data.get("question_title", ""))
    default_values = task_data.get("defaultValues") or task_data.get("default_values") or []
    # 仅在没有 exercises 时才 fallback 到 defaultValues
    if not exercises and (question_title or default_values):
        q_parts = []
        if question_title:
            q_parts.append(f'<h4 class="question-title">{_clean_html_marks(question_title)}</h4>')
        if default_values:
            # defaultValues may contain exercise-like objects; try to render them
            for dv_idx, dv in enumerate(default_values):
                if isinstance(dv, dict):
                    dv_content = _safe_str(
                        dv.get("content") or dv.get("title") or dv.get("stem")
                        or dv.get("question") or ""
                    )
                    dv_content = _clean_html_marks(dv_content)
                    dv_placeholder = _safe_str(dv.get("placeholder") or dv.get("hint") or "")
                    dv_answer = _safe_str(
                        dv.get("referenceAnswer") or dv.get("reference_answer")
                        or dv.get("answer") or dv.get("analysis")
                        or dv.get("defaultAnswer")
                        or dv.get("default_answer") or dv.get("value") or ""
                    )
                    dv_answer = _clean_html_marks(dv_answer)
                    dv_html = f'<div class="exercise-item" data-index="{dv_idx+1}">'
                    if dv_content:
                        dv_html += f'<p class="exercise-question">{dv_content}</p>'
                    if dv_placeholder:
                        dv_html += f'<p class="exercise-placeholder"><em>{dv_placeholder}</em></p>'
                    if dv_answer:
                        dv_html += f'<blockquote class="exercise-answer">{dv_answer}</blockquote>'
                    dv_html += '</div>'
                    q_parts.append(dv_html)
                else:
                    q_parts.append(f'<p>{dv}</p>')
            if not q_parts and default_values:
                # Fallback: show as raw JSON count
                q_parts.append(
                    f'<div class="question-data">[共 {len(default_values)} 道题]</div>'
                )
        parts.append('<div class="question-block">' + "\n".join(q_parts) + "</div>")
    
    # ── 如果什么内容都没有，保存基本信息 ────────────────────────────────────────
    if not parts:
        parts.append(
            f'<div class="empty-task">'
            f'<p><em>任务: {task_data.get("name", "")} (type={task_type})</em></p>'
            f'</div>'
        )
    
    # 包装在任务容器里
    task_id = task_data.get("id", "")
    return (
        f'<div class="task-container" data-task-id="{task_id}" data-task-type="{task_type}">\n'
        + "\n".join(parts)
        + "\n</div>"
    )


async def _fetch_user_content(
    client,
    api_base: str,
    content_id: int,
    headers: dict,
) -> Optional[dict]:
    """
    Call /api/user/course-contents/{content_id} to get FULL content data.
    This is the same API used by the Pointhouse frontend, which returns
    complete task data including exercises with referenceAnswer, notes,
    transcript, paragraphs, etc.

    Returns the full JSON response or None on failure.
    """
    url = f"{api_base}/api/user/course-contents/{content_id}"
    try:
        r = await client.get(url, headers=headers)
        if r.status_code == 200:
            data = r.json()
            logger.info(
                f"[Pointhouse] user-content {content_id}: success, "
                f"keys={sorted(data.keys()) if isinstance(data, dict) else type(data).__name__}"
            )
            return data
        else:
            logger.warning(
                f"[Pointhouse] user-content {content_id}: status={r.status_code}"
            )
    except Exception as e:
        logger.warning(f"[Pointhouse] user-content {content_id}: error={e}")
    return None


def _extract_tasks_from_user_content(content_data: dict) -> Dict[int, dict]:
    """
    Extract task data from /api/user/course-contents/{id} response.
    The response may contain task data nested under various keys.
    Returns a dict mapping task_id -> task_data.

    The user content API may return data in various formats:
    - {"tasks": [{id, type, exercises, notes, ...}, ...]}
    - {"courseTasks": [{id, type, exercises, ...}, ...]}
    - {"courseContent": {"tasks": [...]}}
    - Single task object with id, exercises, notes, etc.
    """
    task_map: Dict[int, dict] = {}

    # Log all top-level keys for debugging
    logger.info(
        f"[Pointhouse] _extract_tasks: top-level keys="
        f"{sorted(content_data.keys()) if isinstance(content_data, dict) else type(content_data).__name__}, "
        f"top-level types={({k: type(v).__name__ for k, v in content_data.items()}) if isinstance(content_data, dict) else 'N/A'}"
    )

    # Unwrap nested containers first
    inner = content_data
    for wrapper_key in ("courseContent", "content", "data", "result"):
        if isinstance(inner.get(wrapper_key), dict):
            inner = inner[wrapper_key]
            logger.info(f"[Pointhouse] _extract_tasks: unwrapped '{wrapper_key}'")

    # Strategy 1: look for a list of tasks under common keys
    for key in ("tasks", "courseTasks", "courseTaskList", "taskList"):
        tasks = inner.get(key)
        if isinstance(tasks, list) and tasks:
            for t in tasks:
                if isinstance(t, dict) and "id" in t:
                    task_map[t["id"]] = t
            if task_map:
                logger.info(
                    f"[Pointhouse] _extract_tasks: found {len(task_map)} tasks "
                    f"under key '{key}'"
                )
                return task_map

    # Strategy 2: the response might have 'courseTaskExercises' or 'exercises'
    # grouped by task
    for key in ("courseTaskExercises", "exercises", "items", "questions"):
        items = inner.get(key)
        if isinstance(items, list) and items:
            for item in items:
                if isinstance(item, dict) and "id" in item:
                    task_map.setdefault(item["id"], item)
            if task_map:
                logger.info(
                    f"[Pointhouse] _extract_tasks: found {len(task_map)} tasks "
                    f"from key '{key}'"
                )
                return task_map

    # Strategy 3: if the response is a single task-like object
    if not task_map and inner.get("id"):
        # Check if it has task-like fields
        has_task_fields = any(
            inner.get(f) is not None
            for f in ("paragraphs", "exercises", "notes", "title", "audioUrl", "videoUrl",
                       "type", "mainTitle", "questionTitle")
        )
        if has_task_fields:
            task_map[inner["id"]] = inner
            logger.info(
                f"[Pointhouse] _extract_tasks: single task object, id={inner['id']}"
            )

    if not task_map:
        logger.warning(
            f"[Pointhouse] _extract_tasks: could not extract any tasks. "
            f"Full response sample: {json.dumps(content_data, ensure_ascii=False)[:1000]}"
        )

    return task_map


async def _build_content_task_cache(
    client,
    api_base: str,
    all_tasks: list,
    headers: dict,
) -> tuple:
    """
    Pre-fetch all unique content_ids via /api/user/course-contents/{id}
    and build a cache mapping task_id -> task_data.
    This batches requests by content_id (each content may contain multiple tasks).

    Returns:
        (task_cache, content_raw_cache)
        - task_cache: Dict[int, dict] mapping task_id -> task_data
        - content_raw_cache: Dict[int, dict] mapping content_id -> raw API JSON response
    """
    # Group tasks by content_id
    content_ids = set()
    for t in all_tasks:
        cid = t.get("content_id")
        if cid is not None:
            content_ids.add(cid)

    logger.info(
        f"[Pointhouse] Building content cache: "
        f"{len(content_ids)} unique content_ids for {len(all_tasks)} tasks"
    )

    task_cache: Dict[int, dict] = {}
    content_raw_cache: Dict[int, dict] = {}  # content_id -> raw API JSON

    for cid in content_ids:
        content_data = await _fetch_user_content(client, api_base, cid, headers)
        if content_data is None:
            continue

        # Store raw content JSON for later use
        content_raw_cache[cid] = content_data

        # Extract task data from the content response
        extracted = _extract_tasks_from_user_content(content_data)
        if extracted:
            task_cache.update(extracted)
            logger.info(
                f"[Pointhouse] content {cid}: extracted {len(extracted)} tasks "
                f"(task_ids={list(extracted.keys())})"
            )
        else:
            # The content_data itself might be the task data for single-task content
            # In this case, map all tasks under this content_id to this data
            tasks_under_cid = [t for t in all_tasks if t.get("content_id") == cid]
            if len(tasks_under_cid) == 1:
                task_id = tasks_under_cid[0]["id"]
                task_cache[task_id] = content_data
                logger.info(
                    f"[Pointhouse] content {cid}: single task, mapped to task_id={task_id}"
                )
            else:
                logger.warning(
                    f"[Pointhouse] content {cid}: could not extract tasks, "
                    f"data keys={sorted(content_data.keys()) if isinstance(content_data, dict) else 'N/A'}"
                )

        # Rate limiting
        await asyncio.sleep(0.2)

    logger.info(
        f"[Pointhouse] Content cache built: {len(task_cache)} tasks cached, "
        f"{len(content_raw_cache)} content JSONs saved"
    )
    return task_cache, content_raw_cache


async def _probe_task_endpoint(
    client,
    api_base: str,
    task_id: int,
    headers: dict,
) -> Optional[dict]:
    """
    按优先级探测 task endpoint，返回第一个 200 的响应数据。
    如果主 endpoint 返回的数据中缺少 exercises，则尝试通过
    子路径 /exercises 获取并合并。
    
    探测顺序：
      1. /api/course-tasks/{task_id}  — 实际验证有效
      2. /api/tasks/{task_id}         — 备选
      3. /api/exercises/{task_id}     — 备选
    """
    task_data = None
    used_ep = None
    endpoints = [
        f"/api/course-tasks/{task_id}",
        f"/api/tasks/{task_id}",
        f"/api/exercises/{task_id}",
    ]
    for ep in endpoints:
        try:
            r = await client.get(f"{api_base}{ep}", headers=headers)
            if r.status_code == 200:
                logger.info(f"[Pointhouse] task {task_id}: 使用 endpoint {ep}")
                task_data = r.json()
                used_ep = ep
                break
        except Exception as e:
            logger.debug(f"[Pointhouse] task {task_id} endpoint {ep} 异常: {e}")
    
    if task_data is None:
        logger.warning(f"[Pointhouse] task {task_id}: 所有 endpoint 均失败")
        return None
    
    # Check if exercises data is missing — try to fetch from sub-endpoints
    has_exercises = bool(
        task_data.get("exercises")
        or task_data.get("questions")
        or task_data.get("courseTaskExercises")
        or task_data.get("items")
    )
    if not has_exercises:
        # Try additional sub-endpoints for exercises data
        exercise_endpoints = [
            f"/api/course-tasks/{task_id}/exercises",
            f"/api/course-tasks/{task_id}/questions",
            f"/api/tasks/{task_id}/exercises",
        ]
        for ex_ep in exercise_endpoints:
            try:
                r = await client.get(f"{api_base}{ex_ep}", headers=headers)
                if r.status_code == 200:
                    ex_data = r.json()
                    # API may return a list directly or an object with items
                    if isinstance(ex_data, list) and ex_data:
                        task_data["exercises"] = ex_data
                        logger.info(
                            f"[Pointhouse] task {task_id}: fetched {len(ex_data)} exercises "
                            f"from {ex_ep}"
                        )
                        break
                    elif isinstance(ex_data, dict):
                        items = (
                            ex_data.get("exercises")
                            or ex_data.get("items")
                            or ex_data.get("questions")
                            or ex_data.get("list")
                        )
                        if items and isinstance(items, list):
                            task_data["exercises"] = items
                            logger.info(
                                f"[Pointhouse] task {task_id}: fetched {len(items)} exercises "
                                f"from {ex_ep} (nested)"
                            )
                            break
                        # If the response itself looks like a single exercise or has content
                        elif ex_data.get("content") or ex_data.get("title"):
                            task_data["exercises"] = [ex_data]
                            logger.info(
                                f"[Pointhouse] task {task_id}: fetched 1 exercise from {ex_ep}"
                            )
                            break
            except Exception as e:
                logger.debug(
                    f"[Pointhouse] task {task_id} exercises endpoint {ex_ep} 异常: {e}"
                )
    
    return task_data


async def _download_pointhouse_media(
    media_urls: List[str],
    material_id: int,
    site_config_id: int,
    db: Session,
    auth_headers: dict,
) -> Dict[str, int]:
    """
    下载 pointhouse 媒体文件。
    策略：
    - 图片（image/*）：下载并存入 DB，替换为本地 /api/v1/media/{id}
    - 视频/音频：体积过大（通常100MB+），不下载，保留原始 CDN URL 直接播放
    返回 {原始URL: asset_id} 映射（仅图片有效）。
    """
    import httpx
    from app.models.media_asset import MediaAsset

    url_to_asset_id: Dict[str, int] = {}
    # 图片大小上限：5MB
    _IMG_MAX = 5 * 1024 * 1024

    async with httpx.AsyncClient(
        timeout=15.0,
        follow_redirects=True,
        headers={**auth_headers, "Accept": "*/*"},
    ) as client:
        for url in media_urls:
            if not url:
                continue
            try:
                # 只下载图片，音视频直接跳过（保留原 URL）
                url_lower = url.lower().split("?")[0]
                is_image = any(url_lower.endswith(ext) for ext in (".jpg", ".jpeg", ".png", ".gif", ".webp", ".svg"))
                is_media = any(url_lower.endswith(ext) for ext in (".mp4", ".mp3", ".m4a", ".m3u8", ".ogg", ".webm", ".wav", ".avi", ".mov"))
                
                if is_media:
                    logger.info(f"[Pointhouse] 音视频保留原始URL: {url}")
                    continue  # 不下载，HTML里保留原始URL
                
                if not is_image:
                    # 用 HEAD 请求探测类型
                    try:
                        head_r = await client.head(url, timeout=5.0)
                        ct = head_r.headers.get("content-type", "")
                        if not ct.startswith("image/"):
                            continue
                        content_length = int(head_r.headers.get("content-length", 0))
                        if content_length > _IMG_MAX:
                            continue
                    except Exception:
                        continue
                
                # 检查是否已存在
                existing = (
                    db.query(MediaAsset)
                    .filter(MediaAsset.material_id == material_id, MediaAsset.url == url)
                    .first()
                )
                if existing:
                    url_to_asset_id[url] = existing.id
                    continue
                
                # 下载图片
                r = await client.get(url, timeout=10.0)
                if r.status_code != 200:
                    continue
                
                data = r.content
                if len(data) > _IMG_MAX:
                    continue
                
                content_type = r.headers.get("content-type", "image/jpeg")
                mime_type = content_type.split(";")[0].strip()
                filename = _extract_filename_from_url(url)
                
                asset = MediaAsset(
                    material_id=material_id,
                    site_config_id=site_config_id,
                    url=url,
                    file_type="image",
                    mime_type=mime_type,
                    filename=filename,
                    data=data,
                    file_size=len(data),
                )
                db.add(asset)
                db.flush()
                url_to_asset_id[url] = asset.id
                logger.info(f"[Pointhouse] 图片已下载: {filename} ({len(data)} bytes) → asset_id={asset.id}")
            
            except Exception as e:
                logger.warning(f"[Pointhouse] 媒体处理异常 {url}: {e}")
                continue
    
    return url_to_asset_id


def _replace_media_urls_in_html(html: str, url_to_asset_id: Dict[str, int]) -> str:
    """将 HTML 中的原始媒体 URL 替换为本地 API 路径 /api/v1/media/{id}"""
    for original_url, asset_id in url_to_asset_id.items():
        local_path = f"/api/v1/media/{asset_id}"
        html = html.replace(original_url, local_path)
    return html


def _extract_media_urls_from_task(task_data: dict) -> List[str]:
    """从 task 数据中提取所有媒体 URL"""
    urls = []
    for field in ["audioUrl", "videoUrl", "vocabularyAudioUrl"]:
        v = task_data.get(field)
        if v and isinstance(v, str) and v.startswith("http"):
            urls.append(v)
    return list(set(urls))


async def _crawl_pointhouse(
    config: SiteConfig,
    db: Session,
    job_id: Optional[str],
    update_cb,
) -> int:
    """
    Pointhouse 平台专用爬虫。
    通过 REST API 获取课程内容，无需 Playwright。
    """
    import httpx
    
    selectors = config.selectors or {}
    api_base = selectors.get("_api_base", "https://www.pointhouse.cn").rstrip("/")
    login_config = selectors.get("_login", {})
    
    username = login_config.get("username", "")
    password = login_config.get("password", "")
    
    if not username or not password:
        raise ValueError("Pointhouse 爬虫需要 _login.username 和 _login.password")
    
    # ── Step 1: 登录 ───────────────────────────────────────────────────────────
    token = await _pointhouse_login(api_base, username, password)
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
        "Accept": "application/json",
        "User-Agent": random.choice(_UA_POOL),
    }
    
    # ── Step 2: 提取 course_id ─────────────────────────────────────────────────
    course_id = _extract_course_id(config.base_url)
    logger.info(f"[Pointhouse] course_id={course_id}, api_base={api_base}")
    
    async with httpx.AsyncClient(timeout=30, follow_redirects=True) as client:
        # ── Step 3: 获取课程目录 ─────────────────────────────────────────────
        r = await client.get(f"{api_base}/api/courses/{course_id}/course-contents", headers=headers)
        r.raise_for_status()
        contents = r.json()
        logger.info(f"[Pointhouse] 课程目录获取成功，顶层节点数={len(contents)}")
        
        # ── Step 3.5: 通过 /api/user/course-contents/{id} 预获取完整内容 ───
        all_tasks = _collect_tasks_dfs(contents)
        total_tasks = len(all_tasks)
        logger.info(f"[Pointhouse] 共发现 {total_tasks} 个 task")

        # Build a cache of task data from the user content API
        # This API returns the same data as the frontend uses,
        # so it includes complete exercises, notes, etc.
        content_cache, content_raw_cache = await _build_content_task_cache(
            client, api_base, all_tasks, headers
        )
        
        # ── Step 4: 遍历所有 task ─────────────────────────────────────────────
        
        saved_count = 0
        
        for idx, task_info in enumerate(all_tasks):
            task_id = task_info["id"]
            task_type = task_info["type"]
            task_name = task_info["name"]
            chapter = task_info["chapter"]
            section = task_info["section"]
            subsection = task_info["subsection"]
            
            # section 显示为 "section > subsection" 形式
            full_section = section
            if subsection:
                full_section = f"{section} > {subsection}" if section else subsection
            
            logger.info(
                f"[Pointhouse] [{idx+1}/{total_tasks}] task_id={task_id} "
                f"type={task_type} name={task_name!r} "
                f"chapter={chapter!r} section={full_section!r}"
            )
            
            # 更新进度
            update_cb(idx + 1, saved_count, total_tasks)
            
            # 检查是否已爬取过
            page_url = f"{api_base}/courses/{course_id}#task-{task_id}"
            existing = db.query(Material).filter(Material.page_url == page_url).first()
            if existing:
                logger.info(f"[Pointhouse] task {task_id} 已存在，跳过")
                continue
            
            # 获取 task 数据 — 优先使用 user content API 缓存的数据
            task_data = content_cache.get(task_id)
            data_source = "user-content-api"
            if task_data is None:
                # Fallback: probe individual task endpoints
                logger.info(
                    f"[Pointhouse] task {task_id} not in content cache, "
                    f"falling back to probe_task_endpoint"
                )
                task_data = await _probe_task_endpoint(client, api_base, task_id, headers)
                data_source = "probe-endpoint"
            if task_data is None:
                logger.warning(f"[Pointhouse] task {task_id} 获取失败，跳过")
                continue
            
            # Log full API response keys for debugging content loss
            logger.debug(
                f"[Pointhouse] task {task_id} (source={data_source}) raw API response: "
                f"{json.dumps({k: type(v).__name__ for k, v in task_data.items()}, ensure_ascii=False)}"
            )
            
            # 渲染 HTML
            content_html = _render_task_to_html(task_data)
            
            # 跳过无实际内容的 task（例如仅作为目录容器的空 passage）
            plain_text = re.sub(r'<[^>]+>', '', content_html).strip()
            is_empty_marker = (
                plain_text.startswith('任务:')
                and '(type=' in plain_text
                and len(plain_text) < 100
            )
            # Also skip passage-type tasks with generic names and no real content
            is_generic_passage = (
                task_type == "passage"
                and task_name.strip().lower() in ("passage", "text", "")
                and len(plain_text) < 50
            )
            if not plain_text or is_empty_marker or is_generic_passage:
                logger.info(
                    f"[Pointhouse] task {task_id} skipped: "
                    f"empty={not plain_text}, marker={is_empty_marker}, "
                    f"generic_passage={is_generic_passage}, "
                    f"plain_text_len={len(plain_text)}, name={task_name!r}"
                )
                continue
            
            # 保存 Material
            # raw_json stores the full content-level API response from /api/user/course-contents/{id}
            raw_content_json = content_raw_cache.get(task_info.get("content_id"))
            material = Material(
                site_config_id=config.id,
                title=task_name,
                content=content_html,
                chapter=chapter,
                section=full_section,
                page_url=page_url,
                crawled_at=datetime.utcnow(),
                raw_json=raw_content_json,
            )
            db.add(material)
            db.flush()  # 获取 material.id
            
            # 下载并替换媒体 URL
            media_urls = _extract_media_urls_from_task(task_data)
            if media_urls:
                logger.info(f"[Pointhouse] task {task_id} 发现 {len(media_urls)} 个媒体文件，开始下载")
                url_to_asset_id = await _download_pointhouse_media(
                    media_urls=media_urls,
                    material_id=material.id,
                    site_config_id=config.id,
                    db=db,
                    auth_headers=headers,
                )
                if url_to_asset_id:
                    material.content = _replace_media_urls_in_html(material.content, url_to_asset_id)
            
            db.commit()
            saved_count += 1
            logger.info(f"[Pointhouse] task {task_id} 已保存 → material_id={material.id}")
            
            # 适当限速，避免请求过于频繁
            await asyncio.sleep(0.3)
    
    logger.info(f"[Pointhouse] 爬取完成，共保存 {saved_count}/{total_tasks} 个 task")
    return saved_count


# ═══════════════════════════════════════════════════════════════════════════════
# ██  通用 Playwright 爬虫（向下兼容）  ██
# ═══════════════════════════════════════════════════════════════════════════════

def _adaptive_extract(soup, selectors: dict, base_url: str = "") -> Dict[str, Any]:
    """
    先尝试配置的 CSS selector，失败则用启发式规则自动提取正文。
    返回 {title, content_md, chapter, section, media_urls}
    """
    import html2text

    h2t = html2text.HTML2Text()
    h2t.ignore_links = False
    h2t.body_width = 0

    result = {
        "title": None,
        "content_md": "",
        "chapter": None,
        "section": None,
        "media_urls": [],
    }

    # ── Title ──
    if selectors.get("title"):
        el = soup.select_one(selectors["title"])
        result["title"] = el.get_text(strip=True) if el else None
    if not result["title"]:
        for tag in ["h1", "h2", ".title", ".course-title", ".lesson-title", "#title"]:
            el = soup.select_one(tag)
            if el and el.get_text(strip=True):
                result["title"] = el.get_text(strip=True)
                break
    if not result["title"]:
        t = soup.find("title")
        result["title"] = t.get_text(strip=True) if t else "未知标题"

    # ── Content ──
    if selectors.get("content"):
        el = soup.select_one(selectors["content"])
        if el:
            result["content_md"] = h2t.handle(str(el))

    if not result["content_md"].strip():
        candidates = []
        for tag in soup.find_all(["article", "main", "section", "div"]):
            text = tag.get_text(strip=True)
            if len(text) > 200:
                html_len = len(str(tag))
                density = len(text) / max(html_len, 1)
                candidates.append((density * len(text), tag))
        if candidates:
            candidates.sort(key=lambda x: x[0], reverse=True)
            best = candidates[0][1]
            result["content_md"] = h2t.handle(str(best))

    # ── Chapter / Section ──
    if selectors.get("chapter"):
        el = soup.select_one(selectors["chapter"])
        result["chapter"] = el.get_text(strip=True) if el else None
    if selectors.get("section"):
        el = soup.select_one(selectors["section"])
        result["section"] = el.get_text(strip=True) if el else None

    # ── 提取媒体 URL ──
    media_urls = []
    for img in soup.find_all("img"):
        src = img.get("src") or img.get("data-src") or img.get("data-original")
        if src:
            abs_url = urljoin(base_url, src) if base_url else src
            if abs_url not in media_urls:
                media_urls.append(abs_url)

    for audio in soup.find_all("audio"):
        src = audio.get("src")
        if src:
            abs_url = urljoin(base_url, src) if base_url else src
            if abs_url not in media_urls:
                media_urls.append(abs_url)
        for source in audio.find_all("source"):
            src = source.get("src")
            if src:
                abs_url = urljoin(base_url, src) if base_url else src
                if abs_url not in media_urls:
                    media_urls.append(abs_url)

    for video in soup.find_all("video"):
        src = video.get("src")
        if src:
            abs_url = urljoin(base_url, src) if base_url else src
            if abs_url not in media_urls:
                media_urls.append(abs_url)
        for source in video.find_all("source"):
            src = source.get("src")
            if src:
                abs_url = urljoin(base_url, src) if base_url else src
                if abs_url not in media_urls:
                    media_urls.append(abs_url)

    result["media_urls"] = media_urls
    return result


async def _download_media_assets(
    media_urls: List[str],
    material_id: int,
    site_config_id: int,
    base_url: str,
    db: Session,
) -> Dict[str, int]:
    """下载媒体文件并存入数据库（通用 Playwright 模式使用）"""
    from app.models.media_asset import MediaAsset
    import httpx

    url_to_asset_id: Dict[str, int] = {}
    same_domain_urls = [url for url in media_urls if _is_same_domain(url, base_url)]
    if not same_domain_urls:
        return url_to_asset_id

    async with httpx.AsyncClient(
        timeout=10.0,
        follow_redirects=True,
        headers={"User-Agent": random.choice(_UA_POOL), "Accept": "*/*"},
    ) as client:
        for url in same_domain_urls:
            try:
                response = await client.get(url)
                if response.status_code != 200:
                    continue
                content_type = response.headers.get("content-type", "")
                mime_type = content_type.split(";")[0].strip()
                file_type = _get_file_type(mime_type)
                data = response.content
                file_size = len(data)
                if file_size > _MAX_MEDIA_SIZE:
                    continue
                filename = _extract_filename_from_url(url)
                existing = (
                    db.query(MediaAsset)
                    .filter(MediaAsset.material_id == material_id, MediaAsset.url == url)
                    .first()
                )
                if existing:
                    url_to_asset_id[url] = existing.id
                    continue
                asset = MediaAsset(
                    material_id=material_id,
                    site_config_id=site_config_id,
                    url=url,
                    file_type=file_type,
                    mime_type=mime_type,
                    filename=filename,
                    data=data,
                    file_size=file_size,
                )
                db.add(asset)
                db.flush()
                url_to_asset_id[url] = asset.id
            except Exception:
                continue

    return url_to_asset_id


def _replace_media_urls_in_content(content: str, url_to_asset_id: Dict[str, int]) -> str:
    """将 Markdown/HTML content 中的原始媒体 URL 替换为本地 API 路径"""
    for original_url, asset_id in url_to_asset_id.items():
        local_path = f"/api/v1/media/{asset_id}"
        content = content.replace(original_url, local_path)
    return content


async def _do_login(page, login_config: dict):
    """Playwright 登录操作"""
    if login_config.get("url"):
        logger.info(f"[Login] 前往登录页: {login_config['url']}")
        await page.goto(login_config["url"], wait_until="networkidle", timeout=30000)
        logger.info(f"[Login] 登录页加载完成，当前URL: {page.url}")
    
    await asyncio.sleep(1.5)
    
    u_sel = login_config.get("username_field", "input[type=text],input[type=tel],input[name*=user],input[name*=phone],input[name*=mobile]")
    p_sel = login_config.get("password_field", "input[type=password]")
    s_sel = login_config.get("submit", "button[type=submit],.login-btn,.btn-login")

    filled_user = False
    for sel in u_sel.split(","):
        try:
            el = page.locator(sel.strip()).first
            if await el.count() > 0:
                await el.fill(login_config["username"])
                logger.info(f"[Login] 用户名已填入 selector={sel.strip()}")
                filled_user = True
                break
        except Exception:
            pass
    if not filled_user:
        logger.warning("[Login] 未找到用户名输入框！")

    await asyncio.sleep(0.5)

    filled_pwd = False
    for sel in p_sel.split(","):
        try:
            el = page.locator(sel.strip()).first
            if await el.count() > 0:
                await el.fill(login_config["password"])
                logger.info(f"[Login] 密码已填入 selector={sel.strip()}")
                filled_pwd = True
                break
        except Exception:
            pass
    if not filled_pwd:
        logger.warning("[Login] 未找到密码输入框！")

    await asyncio.sleep(0.5)

    clicked = False
    for sel in s_sel.split(","):
        try:
            el = page.locator(sel.strip()).first
            if await el.count() > 0:
                await el.click()
                logger.info(f"[Login] 已点击提交 selector={sel.strip()}")
                clicked = True
                break
        except Exception:
            pass
    if not clicked:
        logger.warning("[Login] 未找到提交按钮！")

    wait_sec = login_config.get("wait_after", 3)
    logger.info(f"[Login] 等待 {wait_sec}s 登录完成...")
    await asyncio.sleep(wait_sec)
    logger.info(f"[Login] 登录后URL: {page.url}")


def _is_login_page(url: str, content: str) -> bool:
    login_keywords = ["login", "signin", "sign-in", "登录", "登陆"]
    url_lower = url.lower()
    return any(k in url_lower for k in login_keywords)


# ═══════════════════════════════════════════════════════════════════════════════
# ██  CrawlerService 主类  ██
# ═══════════════════════════════════════════════════════════════════════════════

class CrawlerService:

    async def _make_browser(self, playwright):
        """创建带反爬配置的浏览器实例（Playwright 模式）"""
        ua = random.choice(_UA_POOL)
        browser = await playwright.chromium.launch(
            headless=True,
            args=[
                "--no-sandbox",
                "--disable-setuid-sandbox",
                "--disable-blink-features=AutomationControlled",
                "--disable-infobars",
            ],
        )
        context = await browser.new_context(
            user_agent=ua,
            viewport={"width": random.randint(1280, 1920), "height": random.randint(800, 1080)},
            locale="zh-CN",
            timezone_id="Asia/Shanghai",
            extra_http_headers={
                "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8",
                "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
            },
        )
        await context.add_init_script(_STEALTH_SCRIPTS)
        return browser, context

    async def test_crawl(self, config: SiteConfig) -> SiteConfigTestResult:
        """
        测试爬取：返回第一个页面/任务的预览信息。
        根据 _platform 字段决定走 API 模式还是 Playwright 模式。
        """
        try:
            selectors = config.selectors or {}
            platform = selectors.get("_platform")
            
            if platform == "pointhouse":
                return await self._test_crawl_pointhouse(config, selectors)
            else:
                return await self._test_crawl_playwright(config, selectors)
        
        except Exception as e:
            return SiteConfigTestResult(
                success=False,
                url=config.base_url,
                error=str(e),
            )

    async def _test_crawl_pointhouse(self, config: SiteConfig, selectors: dict) -> SiteConfigTestResult:
        """Pointhouse API 模式的测试爬取"""
        import httpx
        
        api_base = selectors.get("_api_base", "https://www.pointhouse.cn").rstrip("/")
        login_config = selectors.get("_login", {})
        
        token = await _pointhouse_login(
            api_base,
            login_config.get("username", ""),
            login_config.get("password", ""),
        )
        headers = {"Authorization": f"Bearer {token}"}
        
        course_id = _extract_course_id(config.base_url)
        
        async with httpx.AsyncClient(timeout=30, follow_redirects=True) as client:
            # 获取课程基本信息
            r_info = await client.get(f"{api_base}/api/courses/{course_id}", headers=headers)
            course_info = r_info.json() if r_info.status_code == 200 else {}
            
            # 获取目录
            r_contents = await client.get(
                f"{api_base}/api/courses/{course_id}/course-contents",
                headers=headers,
            )
            contents = r_contents.json() if r_contents.status_code == 200 else []
            all_tasks = _collect_tasks_dfs(contents)
            
            # 获取第一个 task 的预览 — 优先使用 user content API
            preview = ""
            title = course_info.get("name") or course_info.get("title") or f"Course {course_id}"
            if all_tasks:
                first_task = all_tasks[0]
                task_data = None

                # Try user content API first
                content_id = first_task.get("content_id")
                if content_id:
                    content_data = await _fetch_user_content(
                        client, api_base, content_id, headers
                    )
                    if content_data:
                        extracted = _extract_tasks_from_user_content(content_data)
                        task_data = extracted.get(first_task["id"])

                # Fallback to probe endpoint
                if task_data is None:
                    task_data = await _probe_task_endpoint(
                        client, api_base, first_task["id"], headers
                    )

                if task_data:
                    html = _render_task_to_html(task_data)
                    # 去除 HTML 标签，取前500字符作预览
                    import re as _re
                    preview = _re.sub(r'<[^>]+>', '', html)[:500]
        
        return SiteConfigTestResult(
            success=True,
            url=config.base_url,
            title=title,
            content_preview=preview,
            sections_count=len(all_tasks),
            has_next_page=False,
        )

    async def _test_crawl_playwright(self, config: SiteConfig, selectors: dict) -> SiteConfigTestResult:
        """通用 Playwright 模式的测试爬取"""
        from playwright.async_api import async_playwright
        from bs4 import BeautifulSoup

        login_config = config.login_config if hasattr(config, "login_config") else (selectors.get("_login") or {})

        async with async_playwright() as p:
            browser, context = await self._make_browser(p)
            page = await context.new_page()

            if login_config:
                await _do_login(page, login_config)

            await page.goto(config.base_url, wait_until="networkidle", timeout=45000)
            await asyncio.sleep(2)
            
            if _is_login_page(page.url, ""):
                if login_config:
                    await _do_login(page, login_config)
                    await page.goto(config.base_url, wait_until="networkidle", timeout=45000)
                    await asyncio.sleep(2)

            html_content = await page.content()
            logger.info(f"[TestCrawl] HTML长度: {len(html_content)}, URL: {page.url}")
            await browser.close()

        soup = BeautifulSoup(html_content, "lxml")
        extracted = _adaptive_extract(soup, selectors, base_url=config.base_url)

        return SiteConfigTestResult(
            success=True,
            url=config.base_url,
            title=extracted["title"],
            content_preview=(extracted["content_md"] or "")[:500],
            sections_count=0,
            has_next_page=False,
        )

    async def crawl_site(
        self,
        config: SiteConfig,
        db: Session,
        job_id: Optional[str] = None,
        redis=None,
        key_prefix: str = "crawler:job:",
    ) -> int:
        """
        主爬取入口。根据 _platform 字段决定使用 API 模式或 Playwright 模式。
        
        Returns:
            saved_count: 成功保存的 material 数量
        """
        selectors = config.selectors or {}
        platform = selectors.get("_platform")
        
        def update_cb(crawled: int, saved: int, total: int):
            if redis and job_id:
                try:
                    job_data = redis.get(f"{key_prefix}{job_id}")
                    if job_data:
                        job_dict = json.loads(job_data)
                        job_dict.update({
                            "crawled_pages": crawled,
                            "saved_materials": saved,
                            "total_pages": total,
                        })
                        redis.set(f"{key_prefix}{job_id}", json.dumps(job_dict), ex=86400 * 7)
                except Exception as e:
                    logger.debug(f"[Redis] 更新进度失败: {e}")
        
        if platform == "pointhouse":
            logger.info(f"[Crawler] 使用 Pointhouse API 模式爬取: {config.base_url}")
            return await _crawl_pointhouse(config, db, job_id, update_cb)
        else:
            logger.info(f"[Crawler] 使用通用 Playwright 模式爬取: {config.base_url}")
            return await self._crawl_playwright(config, db, update_cb)

    async def _crawl_playwright(self, config: SiteConfig, db: Session, update_cb) -> int:
        """通用 Playwright 爬虫实现"""
        from playwright.async_api import async_playwright
        from bs4 import BeautifulSoup

        selectors = config.selectors or {}
        login_config = config.login_config if hasattr(config, "login_config") else (selectors.get("_login") or {})

        saved_count = 0
        visited_urls: set = set()
        urls_to_crawl: List[str] = [config.base_url]

        async with async_playwright() as p:
            browser, context = await self._make_browser(p)

            if login_config:
                page = await context.new_page()
                await _do_login(page, login_config)
                await page.close()

            while urls_to_crawl:
                current_url = urls_to_crawl.pop(0)
                if current_url in visited_urls:
                    continue
                visited_urls.add(current_url)

                try:
                    page = await context.new_page()
                    logger.info(f"[Crawl] 正在抓取: {current_url}")
                    await page.goto(current_url, wait_until="networkidle", timeout=45000)
                    await asyncio.sleep(2)
                    
                    try:
                        await page.wait_for_selector("body :not(script):not(style):not(head)", timeout=5000)
                    except Exception:
                        pass

                    if _is_login_page(page.url, ""):
                        logger.warning(f"[Crawl] 被重定向到登录页: {page.url}，尝试重新登录")
                        await page.close()
                        if login_config:
                            login_page = await context.new_page()
                            await _do_login(login_page, login_config)
                            await login_page.close()
                            page = await context.new_page()
                            await page.goto(current_url, wait_until="networkidle", timeout=45000)
                            await asyncio.sleep(2)
                        else:
                            continue

                    html_content = await page.content()
                    logger.info(f"[Crawl] 页面HTML长度: {len(html_content)}, 最终URL: {page.url}")
                    await page.close()
                except Exception as e:
                    logger.error(f"[Crawl] 抓取失败 {current_url}: {e}")
                    continue

                soup = BeautifulSoup(html_content, "lxml")
                extracted = _adaptive_extract(soup, selectors, base_url=current_url)
                
                logger.info(
                    f"[Crawl] 提取结果 - 标题: {extracted['title']!r}, "
                    f"正文长度: {len(extracted['content_md'])}, "
                    f"媒体数: {len(extracted.get('media_urls', []))}"
                )

                if extracted["content_md"].strip():
                    existing = db.query(Material).filter(Material.page_url == current_url).first()
                    if not existing:
                        material = Material(
                            site_config_id=config.id,
                            title=extracted["title"],
                            content=extracted["content_md"],
                            chapter=extracted["chapter"],
                            section=extracted["section"],
                            page_url=current_url,
                            crawled_at=datetime.utcnow(),
                        )
                        db.add(material)
                        db.flush()

                        media_urls = extracted.get("media_urls", [])
                        if media_urls:
                            url_to_asset_id = await _download_media_assets(
                                media_urls=media_urls,
                                material_id=material.id,
                                site_config_id=config.id,
                                base_url=current_url,
                                db=db,
                            )
                            if url_to_asset_id:
                                material.content = _replace_media_urls_in_content(
                                    material.content, url_to_asset_id
                                )

                        db.commit()
                        saved_count += 1

                update_cb(len(visited_urls), saved_count, len(visited_urls) + len(urls_to_crawl))

                if selectors.get("next_page"):
                    next_el = soup.select_one(selectors["next_page"])
                    if next_el:
                        href = next_el.get("href")
                        if href:
                            next_url = urljoin(current_url, href)
                            if next_url not in visited_urls:
                                urls_to_crawl.append(next_url)

                await asyncio.sleep(_random_delay(1.5, 4.0))

            await browser.close()

        return saved_count
