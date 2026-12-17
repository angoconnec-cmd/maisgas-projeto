"use strict";
const $ = (id) => document.getElementById(id);
const config = window.MAISGAS_ADMIN_CONFIG;
const adminGoogleReturn = "https://maisgas-admin.vercel.app/";
const googleLoginButton = $("admin-google-login");
const isOfficialAdmin = window.location.origin === new URL(adminGoogleReturn).origin;
const returnQuery = new URLSearchParams(window.location.search);
const returnFragment = new URLSearchParams(window.location.hash.slice(1));
const googleErrorKeys = ["error", "error_code", "error_description"];
const fragmentHasError = googleErrorKeys.some(key => returnFragment.has(key));
const googleReturnAttempt = isOfficialAdmin && (returnQuery.has("code") ||
  googleErrorKeys.some(key => returnQuery.has(key)) || fragmentHasError);
const client = window.supabase.createClient(config.url, config.publishableKey, {
  auth: { storage: sessionStorage, storageKey: "maisgas-admin-auth", flowType: "pkce" },
});
const labels = {
  pending: "Pendente",
  approved: "Aprovado",
  rejected: "Rejeitado",
  car: "Carro",
  van: "Carrinha",
  tricycle: "Triciclo",
  motorcycle: "Mota",
  motorbike: "Mota",
  truck: "Camião",
  searching: "À procura",
  accepted: "Aceite",
  buying: "Em recolha",
  on_the_way: "A caminho",
  delivered: "Entregue",
  cancelled: "Cancelado",
  customer: "Cliente",
  driver: "Entregador",
  admin: "Admin",
  active: "Activo",
  blocked: "Bloqueado",
  created: "Criado",
  out_of_stock: "Sem stock",
  assigned: "Entregador atribuído",
};
const supportLabels = {
  open: "Aberto", in_progress: "Em atendimento", resolved: "Resolvido",
};
const supportCategories = {
  delay: "Atraso", no_show: "Entregador não apareceu", change_driver: "Trocar entregador",
  complaint: "Reclamação", other: "Outro assunto", suspension_appeal: "Contestação de suspensão",
};
const supportLimit = 100;
function supportLabel(choices, value) {
  return Object.hasOwn(choices, value) ? choices[value] : "—";
}
const sections = {
  drivers: {
    title: "Entregadores",
    columns: [
      "id",
      "plate",
      "vehicle",
      "approval_status",
      "online",
      "training_completed",
      "created_at",
    ],
    headers: [
      "Entregador",
      "Veículo",
      "Estado",
      "Instruções",
      "Disponibilidade",
      "Cadastro",
    ],
    search: "plate",
    filters: ["pending", "approved", "rejected"],
    filter: "approval_status",
  },
  orders: {
    title: "Pedidos",
    columns: ["id", "status", "item_summary", "total", "zone_name", "created_at"],
    headers: ["Pedido e produto", "Estado", "Zona", "Total", "Criado em"],
    search: "id",
    filters: [
      "created",
      "searching",
      "accepted",
      "buying",
      "on_the_way",
      "delivered",
      "cancelled",
      "out_of_stock",
    ],
    filter: "status",
  },
  profiles: {
    title: "Contas",
    columns: ["name", "email", "phone", "role", "state", "last_sign_in_at"],
    headers: ["Nome", "Email", "Telefone", "Perfil", "Estado", "Último acesso"],
    filters: ["customer", "driver", "admin"],
    filter: "role",
  },
  products: {
    title: "Produtos",
    columns: ["id", "name", "size", "price", "active"],
    headers: ["Código", "Nome", "Peso (kg)", "Preço (Kz)", "Activo"],
    search: "name",
    filters: [],
  },
  zones: {
    title: "Zonas de entrega",
    columns: [
      "id",
      "name",
      "province",
      "delivery_fee",
      "availability",
      "active",
    ],
    headers: [
      "Código",
      "Nome",
      "Província",
      "Taxa (Kz)",
      "Disponibilidade",
      "Autorizada pelo admin",
    ],
    search: "name",
    filters: [],
  },
};
let tab = "overview",
  page = 0,
  total = 0,
  rows = [],
  generation = 0,
  authorized = false,
  saving = false,
  currentUser;
const pageSize = 25;
let saveAction = null;
let authorizationVersion = 0;
const notificationInterval = 15000;
const defaultTitle = document.title;
let notificationTimer = null;
let notificationRequest = null;
let lastUnread = null;
let notificationError = null;
let notificationRowsKey = null;
let notificationOperationsKey = null;

function closeNotifications(restoreFocus = false) {
  $("notifications-panel").hidden = true;
  $("notifications-toggle").setAttribute("aria-expanded", "false");
  if (restoreFocus && authorized) $("notifications-toggle").focus();
}
function resetNotifications() {
  clearInterval(notificationTimer);
  notificationTimer = notificationRequest = lastUnread = notificationError = notificationRowsKey = notificationOperationsKey = null;
  closeNotifications();
  $("notifications-list").replaceChildren();
  $("notifications-queues").replaceChildren();
  $("notifications-operations").hidden = true;
  $("notifications-badge").hidden = true;
  $("notifications-badge").textContent = "";
  $("notifications-live").textContent = "";
  $("notifications-summary").textContent = "A verificar novidades…";
  $("notifications-toggle").setAttribute("aria-label", "Notificações");
  document.title = defaultTitle;
}
function formatUnread(count) {
  return count === 1 ? "1 atendimento com novidades" : `${fmt.format(count)} atendimentos com novidades`;
}
function renderNotificationOperations(operations) {
  const key = JSON.stringify(operations);
  if (!operations || key === notificationOperationsKey) return;
  notificationOperationsKey = key;
  const rows = [
    ["pending_drivers", "Candidaturas por rever", "drivers", {status: "pending"}],
    ["unassigned_orders", "Pedidos sem entregador", "orders", {queue: "unassigned"}],
    ["late_orders", "Entregas atrasadas", "orders", {queue: "late"}],
  ];
  $("notifications-queues").replaceChildren(...rows.map(([key,label,view,filters]) => {
    const button = tableAction("", async () => {
      closeNotifications();
      await selectTab(view, filters, false);
      $("title").focus();
    });
    button.classList.add("notification-queue");
    button.append(node("span", label), node("strong", fmt.format(operations[key] ?? 0)));
    return button;
  }));
  $("notifications-operations").hidden = false;
}
function renderNotifications(data) {
  const count = Number(data?.unread);
  if (!Number.isSafeInteger(count) || count < 0 || !Array.isArray(data?.rows)) throw new Error("invalid_notifications");
  const badge = $("notifications-badge");
  badge.hidden = count === 0;
  badge.textContent = count > 99 ? "99+" : String(count);
  $("notifications-toggle").setAttribute("aria-label", count ? `Notificações: ${formatUnread(count)}` : "Notificações");
  document.title = count ? `(${count}) ${defaultTitle}` : defaultTitle;
  const message = count ? formatUnread(count) + "." : "Tudo em dia. Não há atendimentos por ler.";
  if ($("notifications-summary").textContent !== message) $("notifications-summary").textContent = message;
  if (count && count > (lastUnread ?? 0) && $("notifications-panel").hidden) {
    $("notifications-live").textContent = formatUnread(count) + ".";
  } else if (!count) {
    $("notifications-live").textContent = "";
  }
  lastUnread = count;
  renderNotificationOperations(data.operations);

  // Do not replace focused controls on routine checks with identical results.
  const key = JSON.stringify(data.rows);
  if (key === notificationRowsKey) return;
  notificationRowsKey = key;
  const list = $("notifications-list");
  const focusedId = list.contains(document.activeElement) ? document.activeElement.dataset.ticketId : null;
  list.replaceChildren(...data.rows.map((ticket) => {
    const item = node("li");
    const appeal = ticket.category === "suspension_appeal";
    const title = appeal ? "Contestação de suspensão" : "Mensagem de apoio";
    const button = tableAction("", async () => {
      closeNotifications();
      if (tab !== "support") {
        try { await selectTab("support", {}, false); } catch (_) { /* Details can load even if list did not. */ }
      }
      await openSupportTicket(ticket.ticket_id);
    });
    button.classList.add("notification-item");
    button.dataset.ticketId = ticket.ticket_id;
    const head = node("span");
    head.className = "notification-item-heading";
    head.append(node("strong", title), node("span", ticket.unread ? "Por ler" : "Vista"));
    if (ticket.unread) button.classList.add("notification-unread");
    const subtitle = [ticket.requester_name || "Conta indisponível",
      appeal ? null : supportLabel(supportCategories, ticket.category),
      supportLabel(supportLabels, ticket.status)].filter(Boolean).join(" · ");
    button.append(head, node("span", subtitle), orderTime(ticket.created_at));
    item.append(button);
    return item;
  }));
  if (!list.children.length) list.append(node("li", "Ainda não há mensagens de apoio."));
  if (focusedId) {
    const replacement = [...list.querySelectorAll("button")].find(button => button.dataset.ticketId === focusedId);
    (replacement || $("notifications-close")).focus();
  }
}
function refreshNotifications(includeOperations = !$("notifications-panel").hidden) {
  if (!authorized) return Promise.resolve();
  const version = authorizationVersion;
  if (notificationRequest?.version === version) {
    if (!includeOperations || notificationRequest.includeOperations) return notificationRequest.promise;
    return notificationRequest.promise.then(() => {
      if (version === authorizationVersion && !$("notifications-panel").hidden) return refreshNotifications(true);
    });
  }
  const request = {version, includeOperations};
  notificationRequest = request;
  request.promise = (async () => {
    try {
      const result = checked(await client.rpc("admin_notifications", {p_include_operations: includeOperations}));
      if (!authorized || version !== authorizationVersion) return;
      renderNotifications(result);
      notificationError = null;
    } catch (error) {
      if (!authorized || version !== authorizationVersion) return;
      if (error.code === "42501") {
        hideApp();
        notify("Já não tem acesso de administrador. Entre novamente.");
        return;
      }
      notificationError = error;
      $("notifications-summary").textContent = "Não foi possível actualizar as notificações. Tente novamente.";
    } finally {
      if (notificationRequest === request) notificationRequest = null;
    }
  })();
  return request.promise;
}
function startNotifications() {
  void refreshNotifications(false);
  notificationTimer = setInterval(() => {
    if (document.visibilityState === "visible") void refreshNotifications();
  }, notificationInterval);
}
async function markSupportSeen(ticket, version) {
  const latest = [...(ticket.messages || [])].reverse().find(message => message.from_team === false && message.id);
  if (!latest || !authorized || version !== authorizationVersion) return;
  try {
    checked(await client.rpc("admin_mark_support_seen", {p_ticket_id: ticket.id, p_message_id: latest.id}));
    await notificationRequest?.promise;
    if (authorized && version === authorizationVersion) await refreshNotifications();
  } catch (_) {
    // A transient failure cannot discard the ticket or count it as read.
  }
}
$("notifications-toggle").onclick = () => {
  if (!authorized) return;
  if (!$("notifications-panel").hidden) { closeNotifications(true); return; }
  $("notifications-panel").hidden = false;
  $("notifications-toggle").setAttribute("aria-expanded", "true");
  $("notifications-close").focus();
  if (!notificationError && lastUnread === null) $("notifications-summary").textContent = "A verificar novidades…";
  void refreshNotifications(true);
};
$("notifications-close").onclick = () => closeNotifications(true);
$("notifications-retry").onclick = () => void refreshNotifications(true);
$("notifications-all-support").onclick = () => {
  if (!authorized || saving) return;
  closeNotifications();
  selectTab("support");
  $("title").focus();
};
document.addEventListener("pointerdown", (event) => {
  if (!$("notifications-panel").hidden && !$("notifications-root").contains(event.target)) closeNotifications();
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && !$("notifications-panel").hidden && !$("dialog").open) {
    event.preventDefault();
    closeNotifications(true);
  }
});
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") void refreshNotifications();
});
window.addEventListener("focus", () => void refreshNotifications());

function notify(message) {
  const target = $("dialog").open ? $("dialog-message") : $("message");
  target.textContent = message;
  target.hidden = false;
}
function checked(result) {
  if (result.error) throw result.error;
  return result.data;
}
function node(tag, text) {
  const element = document.createElement(tag);
  if (text != null) element.textContent = text;
  return element;
}
function display(value, key) {
  if (value == null) return "—";
  if (typeof value === "boolean") return value ? "Sim" : "Não";
  if (key.endsWith("_at")) return formatTime(value);
  return labels[value] || String(value);
}
async function action(callback) {
  if (saving) return;
  saving = true;
  try {
    await callback();
  } catch (error) {
    console.error("Falha administrativa", error.code || error.name);
    notify(
      "Não foi possível concluir. Verifique a ligação e as permissões da conta.",
    );
  } finally {
    saving = false;
  }
}
let adminGrantTarget = null;
const adminGrantDialog = $("admin-grant-dialog");
const adminGrantForm = $("admin-grant-form");
const adminGrantEmail = $("admin-grant-email");
const adminGrantSubmit = $("admin-grant-submit");
const adminGrantStatus = $("admin-grant-status");

function resetAdminGrant() {
  adminGrantTarget = null;
  adminGrantForm.reset();
  adminGrantEmail.readOnly = false;
  adminGrantSubmit.disabled = false;
  $("admin-grant-cancel").disabled = false;
  adminGrantSubmit.textContent = "Verificar conta";
  adminGrantStatus.textContent = "";
}
$("admin-grant-open").onclick = () => {
  if (!authorized || tab !== "admin-access" || $("admin-grant-open").hidden) return;
  resetAdminGrant();
  adminGrantDialog.showModal();
  adminGrantEmail.focus();
};
$("admin-grant-cancel").onclick = () => adminGrantDialog.close();
adminGrantForm.onsubmit = async (event) => {
  event.preventDefault();
  if (!authorized || $("admin-grant-open").hidden || adminGrantSubmit.disabled) return;
  const version = authorizationVersion;
  const target = adminGrantTarget;
  const email = target?.email || adminGrantEmail.value.trim();
  adminGrantSubmit.disabled = true;
  $("admin-grant-cancel").disabled = true;
  adminGrantStatus.textContent = "A verificar…";
  try {
    const data = checked(await client.rpc("admin_grant_panel_access", {
      p_email: email, p_target: target?.user_id || null,
    }));
    if (version !== authorizationVersion || !adminGrantDialog.open) return;
    if (data?.status === "ready" && !target) {
      adminGrantTarget = data;
      adminGrantEmail.value = data.email;
      adminGrantEmail.readOnly = true;
      adminGrantSubmit.textContent = "Confirmar acesso";
      adminGrantStatus.textContent = "Confirma o e-mail acima. Esta conta terá acesso administrativo ao painel.";
    } else if (data?.status === "granted" && target) {
      adminGrantDialog.close();
      await load();
      if (version === authorizationVersion) notify("Acesso administrativo concedido a " + email + ".");
    } else {
      adminGrantTarget = null;
      adminGrantEmail.readOnly = false;
      adminGrantSubmit.textContent = "Verificar conta";
      adminGrantStatus.textContent = ({
        already_admin: "Esta conta já é administradora.",
        not_eligible: "Conta não disponível. Confirma o e-mail e se a pessoa já entrou no +Gás com Google.",
        invalid_email: "Introduz um e-mail válido.",
      })[data?.status] || "Não foi possível verificar a conta.";
    }
  } catch (error) {
    if (version !== authorizationVersion || !adminGrantDialog.open) return;
    adminGrantStatus.textContent = error?.code === "42501"
      ? "A tua sessão não tem permissão para conceder acesso."
      : "Não foi possível concluir. Verifica a ligação e tenta novamente.";
  } finally {
    if (version === authorizationVersion) {
      $("admin-grant-cancel").disabled = false;
      adminGrantSubmit.disabled = false;
    }
  }
};
adminGrantDialog.addEventListener("cancel", (event) => {
  if (adminGrantSubmit.disabled) event.preventDefault();
});
async function updateAdminGrantPermission(version) {
  try {
    const allowed = checked(await client.rpc("admin_can_grant_panel_access"));
    if (authorized && version === authorizationVersion && allowed === true) {
      $("admin-access-tab").hidden = false;
    }
  } catch (_) {
    // Unavailable delegation must not prevent ordinary panel access.
  }
}

function hideApp() {
  $("admin-access-tab").hidden = true;
  $("admin-grant-open").hidden = true;
  clearAdminAccess();
  adminGrantDialog.close();
  resetAdminGrant();
  operations.clear();
  $('mfa').hidden = true;
  $('mfa-qr').removeAttribute('src');
  $('mfa-code').value = '';
  factorId = null;
  authorized = false;
  authorizationVersion++;
  resetNotifications();
  generation++;
  rows = [];
  $("app").hidden = true;
  $("login").hidden = false;
  $("tbody").replaceChildren();
  $("support-rows").replaceChildren();
  $("support-count").textContent = "";
  $("metrics").replaceChildren();
  $("attention").replaceChildren();
  $("recent").replaceChildren();
  $("identity").textContent = "";
  $("updated").textContent = "";
  currentUser = null;
  $("message").hidden = true;
  $("fields").replaceChildren();
  $("dialog").close();
}
async function authenticate() {
  hideApp();
  const version = authorizationVersion;
  const user = checked(await client.auth.getUser())?.user;
  if (version !== authorizationVersion) return;
  if (!user) {
    hideApp();
    return;
  }
  const permitted = await client.rpc("admin_membership");
  if (version !== authorizationVersion) return;
  if (permitted.error || permitted.data !== true) {
    await client.auth.signOut({ scope: "local" });
    hideApp();
    notify("Esta conta não tem acesso à administração.");
    return;
  }
  const assurance = checked(await client.auth.mfa.getAuthenticatorAssuranceLevel());
  if (assurance.currentLevel !== 'aal2') {
    await showMfa();
    return;
  }
  const access = await client.rpc("admin_panel_allowed");
  if (version !== authorizationVersion) return;
  if (access.error || access.data !== true) {
    await client.auth.signOut({ scope: "local" });
    if (version === authorizationVersion) {
      hideApp();
      notify("Esta conta não tem acesso activo à administração.");
    }
    return;
  }
  $('mfa').hidden = true;
  $('mfa-code').value = '';
  $('mfa-qr').removeAttribute('src');
  currentUser = user;
  authorized = true;
  $("login").hidden = true;
  $("app").hidden = false;
  $("identity").textContent = user.email;
  startNotifications();
  void updateAdminGrantPermission(version);
  await selectTab("overview", {}, false);
}
if (isOfficialAdmin) {
  googleLoginButton.hidden = false;
  $("admin-google-divider").hidden = false;
  googleLoginButton.onclick = () => action(async () => {
    googleLoginButton.disabled = true;
    const passwordButton = $("login-form").querySelector('button[type="submit"]');
    passwordButton.disabled = true;
    let redirectStarted = false;
    try {
      const { data, error } = await client.auth.signInWithOAuth({
        provider: "google",
        options: { redirectTo: adminGoogleReturn, queryParams: { prompt: "select_account" } },
      });
      redirectStarted = !error && Boolean(data?.url);
      if (!redirectStarted) notify("Não foi possível abrir a entrada com Google. Tente novamente ou use a palavra-passe do +Gás.");
    } finally {
      if (!redirectStarted) {
        googleLoginButton.disabled = false;
        passwordButton.disabled = false;
      }
    }
  });
  // A browser can restore this page from memory when the user backs out of Google.
  window.addEventListener("pageshow", event => {
    if (!event.persisted) return;
    googleLoginButton.disabled = false;
    $("login-form").querySelector('button[type="submit"]').disabled = false;
  });
}
$("login-form").onsubmit = (event) => {
  event.preventDefault();
  action(async () => {
    const data = new FormData(event.target);
    const result = await client.auth.signInWithPassword({
      email: data.get("email").trim(),
      password: data.get("password"),
    });
    event.target.elements.password.value = "";
    if (result.error) {
      notify(
        "Não foi possível entrar. Verifique o email, a palavra-passe e a confirmação do email.",
      );
      return;
    }
    await authenticate();
  });
};
$("logout").onclick = () =>
  action(async () => {
    checked(await client.auth.signOut({ scope: "local" }));
    hideApp();
    notify("Sessão terminada.");
  });
client.auth.onAuthStateChange((event) => {
  if (event === "SIGNED_OUT") hideApp();
  if (event === "TOKEN_REFRESHED" && authorized) {
    const version = authorizationVersion;
    setTimeout(async () => {
      if (version !== authorizationVersion || !authorized) return;
      try {
        const permission = await client.rpc("admin_panel_allowed");
        if (version !== authorizationVersion || !authorized || (!permission.error && permission.data === true)) return;
      } catch (_) {
        if (version !== authorizationVersion) return;
      }
      hideApp();
      notify("Não foi possível confirmar o acesso de administrador. Entre novamente.");
    }, 0);
  }
});
const dateTime = new Intl.DateTimeFormat("pt-AO", {
  timeZone: "Africa/Luanda", dateStyle: "short", timeStyle: "short",
});
const fmt = new Intl.NumberFormat("pt-AO");
function formatTime(value) {
  const date = new Date(value);
  return value && Number.isFinite(date.getTime()) ? dateTime.format(date) : "—";
}
function fillSelect(id, title, values) {
  $(id).replaceChildren(new Option(title, ""));
  for (const item of values) {
    const [value, label] = Array.isArray(item) ? item : [item, labels[item] || item];
    $(id).add(new Option(label, value));
  }
}
function selectTab(next, filters = {}, invoke = true) {
  tab = next;
  page = 0;
  rows = [];
  total = 0;
  $("tbody").replaceChildren();
  $("thead").replaceChildren();
  $("count").textContent = "";
  $("page").textContent = "";
  $("previous").disabled = $("next").disabled = $("export").disabled = true;
  $("search").value = "";
  $("title").textContent = tab === "admin-access" ? "Administradores" : tab === "support" ? "Apoio ao cliente" : sections[tab]?.title || "Visão geral";
  document.querySelectorAll("[data-tab]").forEach((button) => {
    const selected = button.dataset.tab === tab;
    button.classList.toggle("selected", selected);
    if (selected) button.setAttribute("aria-current", "page");
    else button.removeAttribute("aria-current");
  });
  $("overview").hidden = tab !== "overview";
  if (tab !== "overview") operations.clear();
  $("records").hidden = ["overview", "support", "admin-access"].includes(tab);
  $("admin-access").hidden = tab !== "admin-access";
  if (tab !== "admin-access") clearAdminAccess();
  $("records").dataset.view = tab;
  $("drivers-intro").hidden = tab !== "drivers";
  $("orders-intro").hidden = tab !== "orders";
  $("support").hidden = tab !== "support";
  $("support-rows").replaceChildren();
  $("support-count").textContent = "";
  $("support-filter").disabled = false;
  if (tab === "support") $("support-filter").value = filters.status || "";
  fillSelect("filter", tab === "profiles" ? "Todos os perfis" : "Todos os estados", sections[tab]?.filters || []);
  fillSelect("filter-state", "Qualquer situação", ["active", "blocked", "pending"]);
  fillSelect("filter-zone", "Todas as zonas", []);
  fillSelect("queue", "Todos os pedidos", [["unassigned", "Sem entregador"], ["late", "Entregas atrasadas"]]);
  $("filter").value = filters.status || "";
  $("queue").value = filters.queue || "";
  $("filter").hidden = !sections[tab]?.filters.length;
  $("filter-state").hidden = tab !== "profiles";
  $("filter-zone").hidden = $("queue").hidden = tab !== "orders";
  $("create").hidden = !["products", "zones"].includes(tab);
  $("search").placeholder = tab === "orders" ? "Referência ou ID do pedido"
    : tab === "drivers" ? "Pesquisar matrícula"
    : tab === "profiles" ? "Nome, email, telefone ou ID" : "Pesquisar nome";
  return invoke ? action(load) : load();
}
document.querySelectorAll("[data-tab]").forEach((button) => {
  button.onclick = () => { if (!saving) selectTab(button.dataset.tab); };
});
$("all-orders").onclick = () => { if (!saving) selectTab("orders"); };
$("refresh").onclick = () => { void refreshNotifications(); action(load); };
$("support-filter").onchange = () => action(load);
$("search-form").onsubmit = (event) => {
  event.preventDefault();
  if (!saving) { page = 0; action(load); }
};
for (const id of ["filter", "filter-state", "filter-zone", "queue"]) {
  $(id).onchange = () => { if (!saving) { page = 0; action(load); } };
}
$("previous").onclick = () => {
  if (!saving && page > 0) { page--; action(load); }
};
$("next").onclick = () => {
  if (!saving && (page + 1) * pageSize < total) { page++; action(load); }
};
function statusCell(value) {
  const chip = node("span", labels[value] || value || "—");
  chip.className = "badge";
  if (["blocked", "rejected"].includes(value)) chip.classList.add("badge-danger");
  if (value === "pending") chip.classList.add("badge-pending");
  if (["delivered", "approved", "active"].includes(value)) chip.classList.add("badge-success");
  return chip;
}
function tableAction(label, callback) {
  const button = node("button", label);
  button.type = "button";
  button.className = "secondary";
  button.onclick = () => action(callback);
  return button;
}
function blankRow(message, count) {
  const tr = node("tr");
  const td = node("td", message);
  td.colSpan = count;
  tr.append(td);
  return tr;
}
const paymentLabels = {cash: "Dinheiro", multicaixa: "Multicaixa"};
const orderReference = (id) => String(id).slice(0, 8).toUpperCase();
const cleanText = (value) => typeof value === "string" ? value.trim() : "";
function money(value) {
  if (value == null || value === "" || !Number.isFinite(Number(value))) return "Não registado";
  const amount = fmt.formatToParts(value).map((part) => part.type === "group" ? "." : part.value).join("");
  return `${amount} Kz`;
}
function orderSummary(row) {
  return {...row, item_summary: orderItems(row.quantity, row.product_name)};
}
function orderItems(quantity, product) {
  return [quantity == null ? "" : `${quantity} ×`, cleanText(product) || "Botija de gás"].filter(Boolean).join(" ");
}
function readableAddress(raw) {
  if (typeof raw === "string") {
    try { raw = JSON.parse(raw); } catch {
      return /^\s*[{}\[\]]/.test(raw) ? {} : {street: cleanText(raw)};
    }
    if (typeof raw === "string") return {street: cleanText(raw)};
  }
  return {label: cleanText(raw?.label), street: cleanText(raw?.street), reference: cleanText(raw?.reference)};
}
function orderStatus(value) {
  const chip = statusCell(Object.hasOwn(labels, value) ? value : null);
  if (["accepted", "buying", "on_the_way"].includes(value)) chip.classList.add("badge-operating");
  return chip;
}
function orderTime(value) {
  if (!value) return node("span", "Sem horário");
  const time = node("time", formatTime(value));
  time.dateTime = value;
  return time;
}
function orderListRow(order) {
  const tr = node("tr");
  tr.className = "order-row";
  tr.setAttribute("role", "row");
  const cell = (kind, ...content) => {
    const td = node("td");
    td.className = `order-list-${kind}`;
    td.setAttribute("role", "cell");
    td.append(...content);
    tr.append(td);
  };
  cell("name", node("strong", order.item_summary), node("small", `#${orderReference(order.id)}`));
  cell("status", orderStatus(order.status));
  cell("zone", node("span", order.zone_name || "Zona não disponível"));
  cell("total", node("strong", money(order.total)));
  cell("date", orderTime(order.created_at));
  const button = tableAction("Ver detalhes", () => detail(order, "orders"));
  button.setAttribute("aria-label", `Ver detalhes do pedido #${orderReference(order.id)}`);
  cell("action", button);
  return tr;
}
function metric(label, value, config) {
  const card = node("article");
  card.className = "metric";
  if (config && value > 0) card.classList.add(`metric-${config.tone}`);
  card.append(node("span", label), node("strong", value == null ? "—" : fmt.format(value)));
  if (config) {
    const button = node("button", config.label);
    button.type = "button";
    button.className = "secondary";
    button.onclick = () => { if (!saving) selectTab(config.tab, config.filters); };
    card.append(button);
  }
  return card;
}
const orderList = (params = {}) => client.rpc("admin_list_orders", {
  p_queue: null, p_status: null, p_zone: null, p_search: null, p_offset: 0, p_limit: 6,
  ...params,
});
async function showOverview(version) {
  const [data, recent] = await Promise.all([
    client.rpc("admin_ops_overview").then(checked),
    orderList().then(checked),
  ]);
  if (version !== generation || !authorized) return;
  $("attention").replaceChildren(
    metric("Cadastros por rever", data.pending_drivers, {tone: "warning", label: "Rever cadastros", tab: "drivers", filters: {status: "pending"}}),
    metric("Pedidos sem entregador", data.unassigned_orders, {tone: "warning", label: "Ver pedidos sem entregador", tab: "orders", filters: {queue: "unassigned"}}),
    metric("Entregas atrasadas", data.late_orders, {tone: "danger", label: "Ver entregas atrasadas", tab: "orders", filters: {queue: "late"}}),
  );
  $("metrics").replaceChildren(
    metric("Pedidos hoje", data.today_orders),
    metric("Entregas concluídas hoje", data.today_completed),
    metric("Entregas em curso", data.in_progress),
    metric("Clientes activos hoje", data.active_customers),
  );
  $("recent").replaceChildren(...(recent.rows || []).map((item) => {
    const order = orderSummary(item);
    const tr = node("tr");
    const status = node("td"); status.append(orderStatus(order.status));
    const cell = node("td"); cell.append(tableAction("Ver detalhes", () => detail(order, "orders")));
    tr.append(node("td", `#${orderReference(order.id)}`), status, node("td", order.zone_name || "Zona não disponível"),
      node("td", order.item_summary), node("td", formatTime(order.created_at)), cell);
    return tr;
  }));
  if (!$("recent").children.length) $("recent").append(blankRow("Ainda não há pedidos.", 6));
}
async function showRecords(version) {
  const section = sections[tab];
  const search = $("search").value.trim();
  let result;
  if (tab === "profiles") {
    result = checked(await client.rpc("admin_list_accounts", {
      p_search: search || null, p_role: $("filter").value || null,
      p_state: $("filter-state").value || null, p_offset: page * pageSize, p_limit: pageSize,
    }));
  } else if (tab === "orders") {
    const reference = search.replace(/^#/, "");
    if (search && !/^(?:[0-9a-f]{8}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$/i.test(reference)) {
      notify("Introduza a referência de 8 caracteres ou o ID completo do pedido.");
      return;
    }
    const zone = $("filter-zone").value;
    const [listing, zoneOptions] = await Promise.all([
      orderList({p_queue: $("queue").value || null, p_status: $("filter").value || null,
        p_zone: zone || null, p_search: reference || null, p_offset: page * pageSize, p_limit: pageSize}).then(checked),
      client.from("zones").select("id,name").order("name").then(checked),
    ]);
    if (version !== generation || !authorized) return;
    fillSelect("filter-zone", "Todas as zonas", zoneOptions.map(({id,name}) => [id, name]));
    $("filter-zone").value = zone;
    result = {...listing, rows: listing.rows.map(orderSummary)};
  } else {
    let query = client.from(tab).select(section.columns.join(","), {count: "exact"})
      .order(tab === "products" || tab === "zones" ? "id" : "created_at", {ascending: false})
      .range(page * pageSize, (page + 1) * pageSize - 1);
    if ($("filter").value) query = query.eq(section.filter, $("filter").value);
    if (search) query = query.ilike(section.search, `%${search.replace(/[\\%_]/g, "\\$&")}%`);
    const response = await query;
    result = {rows: checked(response), total: response.count};
  }
  if (version !== generation || !authorized) return;
  rows = result.rows || [];
  total = result.total || 0;
  const driversView = tab === "drivers";
  const driverProfiles = new Map();
  if (driversView && rows.length) {
    const profiles = await client.from("profiles").select("id,name").in("id", rows.map(({id}) => id));
    if (version !== generation || !authorized) return;
    if (!profiles.error) for (const profile of profiles.data || []) driverProfiles.set(profile.id, profile);
  }
  const head = node("tr");
  for (const name of [...section.headers, "Acções"]) {
    const th = node("th", name); th.scope = "col"; th.setAttribute("role", "columnheader"); head.append(th);
  }
  head.setAttribute("role", "row");
  $("thead").replaceChildren(head);
  $("tbody").replaceChildren(...rows.map((row) => {
    if (driversView) return driverListRow(row, driverProfiles.get(row.id));
    if (tab === "orders") return orderListRow(row);
    const tr = node("tr");
    for (const key of section.columns) {
      const td = node("td");
      if (["status", "state", "approval_status"].includes(key)) td.append(statusCell(row[key]));
      else if (tab === "zones" && key === "availability") {
        td.textContent = ({available: "Disponível", low: "Limitada", unavailable: "Indisponível"})[row[key]] || "—";
      } else td.textContent = display(row[key], key);
      tr.append(td);
    }
    const td = node("td");
    const view = tab;
    td.append(tableAction(["products", "zones"].includes(view) ? "Editar" : "Ver detalhes", () => detail(row, view)));
    tr.append(td);
    return tr;
  }));
  if (!rows.length) $("tbody").append(blankRow(driversView ? "Nenhuma candidatura encontrada. Experimente outro filtro." : tab === "orders" ? "Nenhum pedido encontrado. Experimente outro filtro." : "Nenhum registo encontrado.", section.headers.length + 1));
  $("count").textContent = `${fmt.format(total)} ${total === 1 ? "registo" : "registos"}`;
  $("page").textContent = `Página ${page + 1} de ${Math.max(1, Math.ceil(total / pageSize))}`;
  $("previous").disabled = page === 0;
  $("next").disabled = (page + 1) * pageSize >= total;
  $("export").disabled = !rows.length;
}
async function showSupport(version) {
  $("support-count").textContent = "A carregar atendimentos…";
  $("support-rows").replaceChildren();
  const current = () => authorized && tab === "support" && version === generation;
  $("support-filter").disabled = true;
  try {
    const tickets = checked(await client.rpc("admin_support_list", {
      p_status: $("support-filter").value || null, p_limit: supportLimit,
    }));
    if (!current()) return;
    if (!Array.isArray(tickets)) throw new Error("invalid_support_list");
    $("support-rows").replaceChildren(...tickets.map((ticket) => {
      const tr = node("tr");
      const state = node("td");
      const badge = node("span", supportLabel(supportLabels, ticket.status));
      badge.className = ticket.status === "resolved" ? "badge badge-success" : "badge";
      state.append(badge);
      const controls = node("td");
      controls.append(tableAction("Abrir atendimento", () => openSupportTicket(ticket.id)));
      tr.append(node("td", ticket.requester_name || "Cliente"),
        node("td", supportLabel(supportCategories, ticket.category)), state,
        node("td", ticket.order_id || "—"), node("td", formatTime(ticket.updated_at)), controls);
      return tr;
    }));
    if (!tickets.length) $("support-rows").append(blankRow("Nenhum atendimento neste estado.", 6));
    $("support-count").textContent = tickets.length === supportLimit ?
      `A mostrar os ${supportLimit} atendimentos mais recentes. Pode filtrar pelo estado.` :
      `${fmt.format(tickets.length)} ${tickets.length === 1 ? "atendimento" : "atendimentos"}`;
  } catch (error) {
    if (current()) $("support-count").textContent = "Não foi possível carregar os atendimentos. Use Actualizar para tentar novamente.";
    throw error;
  } finally {
    if (current()) $("support-filter").disabled = false;
  }
}
async function openSupportTicket(ticketId) {
  const version = authorizationVersion;
  const ticket = checked(await client.rpc("admin_support_get", {p_ticket_id: ticketId}));
  if (!authorized || version !== authorizationVersion || tab !== "support") return;
  if (!ticket || ticket.id !== ticketId) throw new Error("invalid_support_ticket");
  openDialog("Atendimento de apoio");
  renderSupportTicket(ticket, version);
  void markSupportSeen(ticket, version);
}
function renderSupportTicket(ticket, version) {
  const section = node("section");
  section.className = "support-ticket";
  const active = () => authorized && version === authorizationVersion &&
    $("dialog").open && section.isConnected;

  async function refreshTicket(focusNext) {
    try {
      const next = checked(await client.rpc("admin_support_get", {p_ticket_id: ticket.id}));
      if (!active()) return false;
      if (!next || next.id !== ticket.id) throw new Error("invalid_support_ticket");
      renderSupportTicket(next, version);
      void markSupportSeen(next, version);
      $(focusNext)?.focus();
    } catch (error) {
      if (active()) {
        console.error("Falha ao actualizar atendimento", error.code || error.name);
        notify("A alteração foi registada. Feche e volte a abrir para ver o estado actualizado.");
      }
      return false;
    }
    if (tab === "support") {
      try { await load(); } catch (_) { /* O aviso de erro já está junto à fila. */ }
    }
    return authorized && version === authorizationVersion && $("dialog").open;
  }

  section.append(node("h3", supportLabel(supportCategories, ticket.category)),
    node("p", `Cliente: ${ticket.requester_name || "Cliente"}`),
    node("p", `Aberto: ${formatTime(ticket.created_at)} · Actualizado: ${formatTime(ticket.updated_at)}`));
  if (ticket.order_id) {
    const order = tableAction("Ver pedido associado", () =>
      detail({id: ticket.order_id}, "orders", ticket));
    order.className = "secondary";
    section.append(node("p", `Pedido: ${ticket.order_id}`), order);
  }

  const buttons = node("div");
  buttons.className = "support-actions";
  const statusLabel = node("label", "Estado deste atendimento");
  statusLabel.htmlFor = "support-ticket-status";
  const status = node("select");
  status.id = "support-ticket-status";
  for (const [key, label] of Object.entries(supportLabels)) status.add(new Option(label, key));
  status.value = ticket.status;
  const update = tableAction("Guardar estado", async () => {
    if (!active() || !Object.hasOwn(supportLabels, status.value) || status.value === ticket.status) return;
    checked(await client.rpc("admin_support_set_status", {
      p_ticket_id: ticket.id, p_status: status.value,
    }));
    if (!active()) return;
    if (await refreshTicket("support-ticket-status")) notify("Estado do atendimento actualizado.");
  });
  update.disabled = true;
  status.onchange = () => { update.disabled = status.value === ticket.status; };
  buttons.append(status, update);
  section.append(statusLabel, buttons, node("h3", "Conversa com o cliente"));

  const history = node("ol");
  history.className = "event-list messages-history";
  history.setAttribute("role", "list");
  history.setAttribute("aria-label", "Mensagens do atendimento");
  for (const message of [...(ticket.messages || [])].sort((a, b) =>
    Date.parse(a.created_at) - Date.parse(b.created_at))) {
    const item = node("li");
    const meta = node("time", formatTime(message.created_at));
    if (message.created_at) meta.dateTime = message.created_at;
    item.append(node("strong", message.from_team === true ? "Equipa de apoio" : ticket.requester_name || "Cliente"),
      node("p", message.body), meta);
    history.append(item);
  }
  if (!history.children.length) history.append(node("li", "Ainda não há mensagens neste atendimento."));
  section.append(history);

  if (ticket.status === "resolved") {
    section.append(node("p", "Este atendimento está resolvido. Altere o estado para retomar a conversa."));
  } else {
    const replyLabel = node("label", "Resposta da equipa");
    replyLabel.htmlFor = "support-reply";
    const reply = node("textarea");
    reply.id = "support-reply";
    reply.rows = 4;
    reply.maxLength = 2000;
    reply.setAttribute("aria-required", "true");
    const send = tableAction("Enviar resposta", async () => {
      if (!active()) return;
      const body = reply.value.trim();
      if (!body || body.length > reply.maxLength) {
        reply.setAttribute("aria-invalid", "true");
        reply.focus();
        notify("Escreva a resposta (até 2.000 caracteres).");
        return;
      }
      checked(await client.rpc("admin_support_reply", {p_ticket_id: ticket.id, p_body: body}));
      if (!active()) return;
      reply.value = "";
      if (await refreshTicket("support-reply")) notify("Resposta enviada.");
    });
    reply.addEventListener("input", () => reply.removeAttribute("aria-invalid"));
    section.append(replyLabel, reply, send);
  }
  $("fields").replaceChildren(section);
}
async function load() {
  if (!authorized) return;
  const version = ++generation;
  $("message").hidden = true;
  if (tab === "overview") { operations.update(); await showOverview(version); }
  else if (tab === "support") await showSupport(version);
  else if (tab === "admin-access") await loadAdminAccess(version);
  else await showRecords(version);
  if (version === generation && authorized) $("updated").textContent = `Actualizado: ${formatTime(Date.now())} (Angola)`;
}
let adminTeam = [];
let adminHistoryCursor = null;

function clearAdminAccess() {
  adminTeam = [];
  adminHistoryCursor = null;
  $("admin-access-search").value = "";
  $("admin-access-status").textContent = "";
  $("admin-access-team").replaceChildren();
  $("admin-access-events").replaceChildren();
  $("admin-access-more").hidden = true;
}
function adminAccessAction(label, css, fn) {
  const button = node("button", label);
  button.type = "button";
  button.className = css;
  button.onclick = fn;
  return button;
}
function renderAdminTeam() {
  const filter = $("admin-access-search").value.trim().toLowerCase();
  const visible = adminTeam.filter(item => String(item.email || "").toLowerCase().includes(filter));
  $("admin-access-status").textContent = !adminTeam.length ? "Sem contas administrativas."
    : !visible.length ? "Nenhuma conta corresponde à pesquisa."
      : visible.length + (visible.length === 1 ? " conta" : " contas");
  $("admin-access-team").replaceChildren(...visible.map(item => {
    const row = node("li");
    const info = node("div");
    const status = node("span", !item.account_active ? "Conta indisponível" : item.paused ? "Acesso suspenso" : "Acesso activo");
    status.className = "admin-access-badge";
    if (item.account_active && !item.paused) status.dataset.active = "true";
    info.append(node("strong", item.email || "Conta sem e-mail"), node("p", item.manager ? "Gestor de acessos" : "Administrador operacional"), status);
    if (item.since) info.append(node("p", "Acesso atribuído em " + formatTime(item.since)));
    const actions = node("div");
    actions.className = "admin-access-row-actions";
    if (item.manager) {
      actions.append(node("small", "Conta protegida"));
    } else {
      if (item.account_active) {
        const label = item.paused ? "Reactivar" : "Suspender";
        const toggle = adminAccessAction(label, "secondary", () => openAdminAccessChange(item, item.paused ? "resumed" : "paused"));
        toggle.setAttribute("aria-label", label + " " + (item.email || "esta conta"));
        actions.append(toggle);
      }
      const remove = adminAccessAction("Remover", "secondary admin-access-danger", () => openAdminAccessChange(item, "revoked"));
      remove.setAttribute("aria-label", "Remover " + (item.email || "esta conta"));
      actions.append(remove);
    }
    row.append(info, actions);
    return row;
  }));
}
const accessLabels = {granted: "Acesso concedido", paused: "Acesso suspenso",
  resumed: "Acesso reactivado", revoked: "Acesso removido"};
function renderAdminHistory(events, append) {
  const items = events.map(event => {
    const item = node("li");
    item.append(node("strong", accessLabels[event.action] || "Acesso actualizado"),
      node("p", (event.target || "Conta não disponível") + " · " + formatTime(event.at)),
      node("p", "Por: " + (event.actor || "Conta não disponível")));
    if (event.reason) item.append(node("p", "Motivo: " + event.reason));
    return item;
  });
  const history = $("admin-access-events");
  if (append) history.append(...items);
  else history.replaceChildren(...(items.length ? items : [node("li", "Ainda não há alterações registadas nesta área.")]));
}
async function loadAdminAccess(version, before = null) {
  const current = () => authorized && tab === "admin-access" && version === generation;
  if (!current()) return;
  $("admin-access-more").disabled = true;
  if (!before) $("admin-access-status").textContent = "A consultar a equipa…";
  try {
    const result = checked(await client.rpc("admin_access_directory", {p_before: before}));
    if (!current()) return;
    if (!before) {
      adminTeam = result.team || [];
      renderAdminTeam();
      $("admin-grant-open").hidden = false;
    }
    renderAdminHistory(result.events || [], Boolean(before));
    adminHistoryCursor = result.next || null;
    $("admin-access-more").hidden = !adminHistoryCursor;
  } catch (error) {
    if (!current()) return;
    if (!before || error?.code === "42501") {
      clearAdminAccess();
      $("admin-grant-open").hidden = true;
    }
    $("admin-access-status").textContent = error?.code === "42501"
      ? "Esta conta não tem autorização para gerir administradores."
      : "Não foi possível carregar os acessos. Tenta actualizar.";
  } finally {
    if (current()) $("admin-access-more").disabled = false;
  }
}
$("admin-access-search").oninput = renderAdminTeam;
$("admin-access-more").onclick = () => {
  if (adminHistoryCursor && !$("admin-access-more").disabled) void loadAdminAccess(generation, adminHistoryCursor);
};
function openAdminAccessChange(item, change) {
  if (!authorized || tab !== "admin-access" || item.manager || saving) return;
  const label = {paused: "Suspender acesso", resumed: "Reactivar acesso", revoked: "Remover acesso"}[change];
  openDialog(label);
  const details = node("p", (item.email || "Esta conta") + ". " + ({
    paused: "A pessoa perde o acesso ao painel até ser reactivada. A conta na app permanece.",
    resumed: "A pessoa volta a poder entrar no painel. Continua a precisar da verificação em dois passos.",
    revoked: "A pessoa deixa de fazer parte da equipa administrativa. Para voltar, terá de ser adicionada novamente. A conta na app permanece.",
  })[change]);
  $("fields").append(details);
  const reason = field("admin_access_reason", "Motivo da alteração", "");
  reason.minLength = 5;
  reason.maxLength = 300;
  $("fields").append(adminAccessAction("Confirmar alteração", change === "revoked" ? "admin-access-danger" : "", () => {
    if (!reason.reportValidity()) return;
    const version = authorizationVersion;
    void action(async () => {
      const result = checked(await client.rpc("admin_change_panel_access", {
        p_target: item.user_id, p_since: item.since, p_action: change, p_reason: reason.value.trim(),
      }));
      if (version !== authorizationVersion) return;
      $("dialog").close();
      await load();
      if (version === authorizationVersion) notify(result === true ? accessLabels[change] + "." : "O acesso já mudou. Confere a lista actualizada.");
    });
  }));
  reason.focus();
}
function openDialog(title, layout = "") {
  $("dialog").dataset.layout = layout;
  $("dialog-kicker").hidden = !["driver-review", "order-review"].includes(layout);
  $("dialog-kicker").textContent = layout === "order-review" ? "Ficha do pedido" : "Revisão de candidatura";
  $("dialog-title").textContent = title;
  $("fields").replaceChildren();
  saveAction = null;
  $("save").hidden = true;
  $("dialog-message").hidden = true;
  if (!$("dialog").open) $("dialog").showModal();
}
$("close").onclick = () => {
  if (!saving) $("dialog").close();
};
$("dialog").addEventListener("cancel", (event) => {
  if (saving) event.preventDefault();
});
$("editor").onsubmit = (event) => {
  event.preventDefault();
  if (saveAction)
    action(async () => {
      await saveAction(new FormData(event.target));
      $("dialog").close();
      await load();
      notify("Alterações guardadas.");
    });
};
function field(name, label, value, type = "text") {
  const wrapper = node("label", label),
    input = node("input");
  input.name = name;
  input.type = type;
  if (type === "checkbox") input.checked = Boolean(value);
  else {
    input.value = value ?? "";
    input.required = true;
  }
  if (type === "number") {
    input.min = name === "size" ? "1" : "0";
    input.step = "1";
    input.max = "2147483647";
  }
  wrapper.append(input);
  $("fields").append(wrapper);
  return input;
}
function editRecord(row = {}) {
  const table = tab;
  openDialog(row.id ? "Editar registo" : "Novo registo");
  field("id", "Código", row.id).readOnly = Boolean(row.id);
  field("name", "Nome", row.name);
  if (table === "products") {
    field("size", "Peso em kg", row.size, "number");
    field("price", "Preço em Kz", row.price, "number");
  } else {
    field("province", "Província", row.province);
    field("delivery_fee", "Taxa de entrega em Kz", row.delivery_fee, "number");
  }
  field("active", table === "zones" ? "Autorizar esta zona" : "Activo", row.active ?? false, "checkbox");
  if (table === "zones") {
    $("fields").append(node("p", "Use «Namibe» no campo Província. A autorização mantém-se mesmo sem entregadores disponíveis. Só um administrador pode alterá-la."));
  }
  $("save").hidden = false;
  saveAction = async (data) => {
    const payload = {
      name: data.get("name").trim(),
      active: data.has("active"),
    };
    if (table === "products") {
      payload.size = Number(data.get("size"));
      payload.price = Number(data.get("price"));
    } else {
      payload.province = data.get("province").trim();
      payload.delivery_fee = Number(data.get("delivery_fee"));
    }
    if (!payload.name) throw new Error("invalid_name");
    const result = await client.rpc("admin_save_catalog", {
      p_table: table,
      p_id: row.id || data.get("id").trim(),
      p_values: payload,
      p_create: !row.id,
    });
    if (checked(result) !== true) throw new Error("not_saved");
  };
}
$("create").onclick = () => {
  if (!saving) editRecord();
};
function detailLine(label, value) {
  $("fields").append(node("p", `${label} — ${value ?? "—"}`));
}
function detailButton(label, callback, cssClass = "") {
  const button = node("button", label);
  button.type = "button";
  button.className = cssClass;
  button.onclick = () => action(callback);
  $("fields").append(button);
}
function appendOrderConversation(orderId, container = $("fields")) {
  const dialog = $("dialog");
  const version = authorizationVersion;
  const pageLimit = 50;
  const section = node("section");
  section.className = "order-chat-review";
  section.setAttribute("aria-labelledby", "order-chat-title");
  const heading = node("h3", "Histórico da conversa do pedido");
  heading.id = "order-chat-title";
  const info = node("p", "Consulte as mensagens apenas para investigar uma ocorrência deste pedido. A consulta e o motivo ficam registados. Só pode ler, não responder.");
  info.id = "order-chat-info";
  const label = node("label", "Motivo da consulta");
  label.htmlFor = "order-chat-reason";
  const reason = node("textarea");
  reason.id = "order-chat-reason";
  reason.rows = 2;
  reason.maxLength = 500;
  reason.setAttribute("aria-required", "true");
  reason.setAttribute("aria-describedby", "order-chat-info order-chat-status");
  const actions = node("div");
  actions.className = "order-chat-actions";
  const review = node("button", "Consultar conversa");
  const older = node("button", "Carregar mensagens anteriores");
  older.className = "secondary";
  older.hidden = true;
  const clear = node("button", "Encerrar consulta");
  clear.className = "secondary";
  clear.hidden = true;
  for (const button of [review, older, clear]) button.type = "button";
  actions.append(review, older, clear);
  const status = node("p");
  status.id = "order-chat-status";
  status.className = "order-chat-status";
  status.setAttribute("role", "status");
  const history = node("ol");
  history.className = "order-chat-history";
  history.setAttribute("role", "list");
  history.setAttribute("aria-label", "Mensagens da conversa");
  history.hidden = true;
  section.append(heading, info, label, reason, actions, status, history);
  container.append(section);

  let reviewedReason = null;
  let beforeId = null;
  let busy = false;
  let sequence = 0;
  const isCurrent = (request) => authorized && version === authorizationVersion &&
    dialog.open && section.isConnected && request === sequence;

  async function read(earlier) {
    if (busy || !isCurrent(sequence) || (earlier && beforeId == null)) return;
    const note = earlier ? reviewedReason : reason.value.trim();
    if (!note || note.length > reason.maxLength) {
      reason.setAttribute("aria-invalid", "true");
      status.textContent = "Indique um motivo para consultar a conversa (até 500 caracteres).";
      reason.focus();
      return;
    }
    reason.removeAttribute("aria-invalid");
    const request = ++sequence;
    busy = true;
    review.disabled = older.disabled = true;
    reason.readOnly = true;
    history.setAttribute("aria-busy", "true");
    status.textContent = "A consultar as mensagens…";
    let focusAfterRead = null;
    try {
      const page = checked(await client.rpc("admin_list_order_messages", {
        p_order_id: orderId,
        p_reason: note,
        p_before_id: earlier ? beforeId : null,
        p_limit: pageLimit,
      })) || [];
      if (!isCurrent(request)) return;
      if (!Array.isArray(page)) throw new Error("invalid_order_chat_page");
      const items = [];
      for (const message of [...page].reverse()) {
        const item = node("li");
        const meta = node("div");
        meta.className = "order-chat-meta";
        const role = message.sender_role === "customer" ? "Cliente" :
          message.sender_role === "driver" ? "Entregador" : "Participante";
        const author = message.sender_name ? `${role} · ${message.sender_name}` : role;
        const stamp = node("time", formatTime(message.created_at));
        if (message.created_at) stamp.dateTime = message.created_at;
        meta.append(node("strong", author), stamp);
        item.append(meta, node("p", message.body));
        items.push(item);
      }
      history.prepend(...items);
      history.hidden = !history.children.length;
      reviewedReason = note;
      beforeId = page.length === pageLimit ? page.at(-1)?.id ?? null : null;
      review.hidden = true;
      clear.hidden = false;
      older.hidden = beforeId == null;
      status.textContent = history.hidden ? "Este pedido não tem mensagens." :
        !page.length ? "Não há mensagens anteriores." :
        `${history.children.length} mensagem(ns) nesta consulta.`;
      // Do not strand keyboard focus when a successful response hides its button.
      if (!earlier || older.hidden) focusAfterRead = older.hidden ? clear : older;
    } catch (error) {
      if (isCurrent(request)) {
        console.error("Falha na consulta da conversa", error.code || error.name);
        status.textContent = "Não foi possível consultar a conversa. Verifique a ligação e as permissões.";
      }
    } finally {
      if (isCurrent(request)) {
        busy = false;
        review.disabled = older.disabled = false;
        reason.readOnly = reviewedReason !== null;
        history.removeAttribute("aria-busy");
        focusAfterRead?.focus();
      }
    }
  }

  reason.addEventListener("input", () => reason.removeAttribute("aria-invalid"));
  review.onclick = () => read(false);
  older.onclick = () => read(true);
  clear.onclick = () => {
    sequence++;
    reviewedReason = beforeId = null;
    busy = false;
    history.replaceChildren();
    history.hidden = older.hidden = clear.hidden = true;
    history.removeAttribute("aria-busy");
    review.hidden = review.disabled = older.disabled = reason.readOnly = false;
    reason.value = "";
    status.textContent = "Consulta encerrada.";
    reason.focus();
  };
}
$("dialog").addEventListener("close", () => {
  if (!$("dialog").open) $("fields").replaceChildren();
});
function appendSupportRequeue(order, ticket, container = $("fields")) {
  if (order.status !== "accepted" || !order.driver_id || ticket.order_id !== order.id ||
      !["open", "in_progress"].includes(ticket.status) ||
      !["change_driver", "no_show"].includes(ticket.category)) return;
  const orderId = order.id;
  const expectedDriverId = order.driver_id;
  const version = authorizationVersion;
  const section = node("section");
  section.className = "support-requeue";
  section.setAttribute("aria-labelledby", "support-requeue-title");
  const title = node("h3", "Relançar pedido");
  title.id = "support-requeue-title";
  const summary = node("p", "Só relance se o cliente pediu ajuda e a botija ainda não foi recolhida. O pedido volta à procura; outro entregador elegível ainda terá de aceitar. Esta acção não atribui um novo entregador.");
  summary.id = "support-requeue-summary";
  const reasonLabel = node("label", "Motivo para relançar");
  reasonLabel.htmlFor = "support-requeue-reason";
  const reason = node("textarea");
  reason.id = "support-requeue-reason";
  reason.rows = 3;
  reason.maxLength = 500;
  reason.setAttribute("aria-required", "true");
  reason.setAttribute("aria-describedby", summary.id);
  const checkLabel = node("label");
  const confirm = node("input");
  confirm.type = "checkbox";
  confirm.setAttribute("aria-required", "true");
  checkLabel.append(confirm, node("span", "Confirmei que a botija ainda não foi recolhida."));
  const active = () => authorized && version === authorizationVersion &&
    $("dialog").open && section.isConnected;
  const relaunch = tableAction("Devolver pedido à procura", async () => {
    if (!active()) return;
    const note = reason.value.trim();
    if (!note || note.length > reason.maxLength || !confirm.checked) return;
    const result = await client.rpc("admin_support_requeue_order", {
      p_order_id: orderId,
      p_expected_driver_id: expectedDriverId,
      p_reason: note,
      p_confirm_no_pickup: true,
    });
    if (!active()) return;
    if (result.error) {
      console.error("Falha ao relançar pedido", result.error.code);
      notify("Não foi possível confirmar o relançamento. Volte a abrir os detalhes e verifique o estado e o entregador antes de tentar novamente.");
      return;
    }
    if (result.data?.order_id !== orderId || result.data.status !== "searching" ||
        result.data.previous_driver_id !== expectedDriverId) {
      notify("Resposta inesperada ao relançar o pedido. Actualize os dados antes de tentar novamente.");
      return;
    }
    section.remove();
    try {
      const updated = await detail({id: orderId}, "orders", ticket);
      if (updated && authorized && version === authorizationVersion && $("dialog").open) {
        notify(updated.status === "searching" && !updated.driver_id
          ? "O pedido voltou à procura. Um novo entregador ainda terá de o aceitar."
          : "Pedido relançado. Confira o estado actualizado; não houve atribuição manual.");
      }
    } catch (error) {
      if (!authorized || version !== authorizationVersion || !$("dialog").open) return;
      console.error("Falha ao actualizar pedido relançado", error.code || error.name);
      notify("O pedido voltou à procura. Feche e volte a abrir os detalhes para actualizar.");
    }
  });
  relaunch.className = "danger-action";
  const validate = () => { relaunch.disabled = !confirm.checked || !reason.value.trim(); };
  reason.addEventListener("input", validate);
  confirm.addEventListener("change", validate);
  validate();
  section.append(title, summary, reasonLabel, reason, checkLabel, relaunch);
  container.append(section);
}
const driverDocuments = [
  ["doc_bi_path", "Bilhete de identidade", "BI"],
  ["doc_licence_path", "Carta de condução", "CC"],
  ["doc_vehicle_path", "Documento do veículo", "DV"],
];
function driverEntity(name, secondary, css = "") {
  const group = node("div");
  group.className = `driver-entity ${css}`;
  const initials = node("span", name.trim().split(/\s+/u).slice(0, 2).map((part) => [...part][0]).join("").toUpperCase() || "E");
  initials.className = "driver-initials";
  initials.setAttribute("aria-hidden", "true");
  const text = node("div");
  text.append(node("strong", name), node("small", secondary));
  group.append(initials, text);
  return group;
}
function driverListRow(row, profile) {
  const tr = node("tr");
  tr.className = "driver-row";
  tr.setAttribute("role", "row");
  const cell = (style, content) => {
    const td = node("td");
    td.className = style;
    td.setAttribute("role", "cell");
    td.append(content);
    tr.append(td);
    return td;
  };
  const name = profile?.name?.trim() || "Entregador";
  cell("driver-person", driverEntity(name, row.plate ? `Matrícula ${row.plate}` : "Sem matrícula"));
  cell("driver-vehicle", node("span", display(row.vehicle, "vehicle")));
  cell("driver-state", statusCell(row.approval_status));
  cell("driver-training", node("span", row.training_completed ? "Concluída" : "Por concluir"));
  cell("driver-online", node("span", row.online ? "Online" : "Offline"));
  cell("driver-date", node("span", formatTime(row.created_at)));
  const button = tableAction("Ver candidatura", () => detail(row, "drivers"));
  button.setAttribute("aria-label", `Ver candidatura de ${name}${row.plate ? `, matrícula ${row.plate}` : ""}`);
  cell("driver-list-action", button);
  return tr;
}
function driverFact(list, label, value) {
  const group = node("div");
  group.append(node("dt", label), node("dd", value || "—"));
  list.append(group);
}
function reviewSection(title, detail) {
  const section = node("section");
  section.className = "driver-review-section";
  section.append(node("h3", title));
  if (detail) section.append(node("p", detail));
  return section;
}
function reviewButton(label, className, handler) {
  const button = node("button", label);
  button.type = "button";
  button.className = className;
  button.onclick = handler;
  return button;
}
function renderDriverReview(row, driver, profile) {
  openDialog(profile.name || "Entregador", "driver-review");
  const root = node("div");
  root.className = "driver-review-body";
  const active = () => authorized && $("dialog").open && root.isConnected;
  const overview = reviewSection("Dados do entregador");
  const intro = node("div");
  intro.className = "driver-review-intro";
  intro.append(
    node("small", row.created_at ? `Enviada em ${formatTime(row.created_at)} · Angola` : "Candidatura à plataforma"),
    statusCell(driver.approval_status),
  );
  const facts = node("dl");
  facts.className = "driver-review-facts";
  driverFact(facts, "Telefone", profile.phone);
  driverFact(facts, "Bilhete de identidade", driver.identity_number);
  driverFact(facts, "Veículo e matrícula", [driver.vehicle && display(driver.vehicle, "vehicle"), driver.plate].filter(Boolean).join(" · "));
  driverFact(facts, "Instruções", driver.training_completed ? "Concluídas" : "Por concluir");
  overview.append(intro, facts);
  if (driver.approval_status === "rejected" && driver.rejection_reason) {
    const previousDecision = node("div");
    previousDecision.className = "driver-review-history";
    previousDecision.append(node("strong", "Motivo da rejeição"), node("p", driver.rejection_reason));
    overview.append(previousDecision);
  }

  const submittedCount = driverDocuments.filter(([key]) => driver[key]).length;
  const documents = reviewSection("Documentos", `${submittedCount} de ${driverDocuments.length} enviados. Os originais ficam em quarentena. Quando estiver pronta, só aparece a pré-visualização recriada.`);
  const list = node("ul");
  const pageControls = new Map();
  const documentKinds = {doc_bi_path:"bi", doc_licence_path:"licence", doc_vehicle_path:"vehicle"};
  let approvalAvailable = false;
  let approve;
  list.className = "driver-document-list";
  for (const [key, label, abbreviation] of driverDocuments) {
    const item = node("li");
    const icon = node("span", abbreviation);
    icon.className = "driver-doc-icon";
    icon.setAttribute("aria-hidden", "true");
    const meta = node("span");
    meta.className = "driver-doc-meta";
    meta.append(node("strong", label), node("small", driver[key] ? "Recebido" : "Por enviar"));
    item.append(icon, meta);
    if (driver[key] && documentKinds[key]) {
      const control = node("div", "Pré-visualização pendente");
      control.className = "driver-doc-control";
      control.setAttribute("aria-live", "polite");
      pageControls.set(documentKinds[key], control);
      item.append(control);
    }
    list.append(item);
  }
  documents.append(list);

  root.append(overview, documents);
  if (driver.approval_status === "pending") {
    const decision = reviewSection("Decisão", "Aprove depois de conferir os dados e os documentos. Para rejeitar, indique o que deve ser corrigido.");
    decision.classList.add("driver-decision");
    const readyForReview = driver.training_completed && submittedCount === driverDocuments.length;
    const rejectPanel = node("div");
    rejectPanel.id = "driver-reject-panel";
    rejectPanel.className = "driver-reject-panel";
    rejectPanel.hidden = true;
    const reasonLabel = node("label", "Motivo da rejeição");
    reasonLabel.htmlFor = "driver-reject-reason";
    const reason = node("textarea");
    reason.id = reasonLabel.htmlFor;
    reason.rows = 3;
    reason.maxLength = 500;
    reason.placeholder = "Ex.: A fotografia do BI não está legível.";
    const reasonError = node("p", "Indique o motivo da rejeição.");
    reasonError.id = "driver-reject-error";
    reasonError.className = "driver-reject-error";
    reasonError.setAttribute("role", "status");
    reasonError.hidden = true;
    reason.setAttribute("aria-describedby", reasonError.id);
    const rejectionActions = node("div");
    rejectionActions.className = "driver-decision-actions";
    const decide = async (approved) => {
      const explanation = approved ? "" : reason.value.trim();
      if (!approved && !explanation) {
        reason.setAttribute("aria-invalid", "true");
        reasonError.hidden = false;
        reason.focus();
        return;
      }
      if (approved && (!readyForReview || !approvalAvailable)) return;
      if (!confirm(approved
        ? "Confirmar aprovação após verificar os documentos?"
        : "Confirmar rejeição do cadastro?")) return;
      const request = checked(await client.rpc("admin_review_driver", {
        p_id: row.id, p_approved: approved, p_reason: explanation || null,
      }));
      if (request !== true) throw new Error("changed");
      if (!active()) return;
      $("dialog").close();
      await load();
      if (authorized) notify(approved ? "Entregador aprovado." : "Candidatura rejeitada.");
    };
    const reject = reviewButton("Rejeitar…", "driver-reject-button", () => {
      rejectPanel.hidden = false;
      actions.hidden = true;
      reject.setAttribute("aria-expanded", "true");
      reason.focus();
    });
    reject.setAttribute("aria-controls", rejectPanel.id);
    reject.setAttribute("aria-expanded", "false");
    const cancel = reviewButton("Voltar", "secondary", () => {
      rejectPanel.hidden = true;
      actions.hidden = false;
      reasonError.hidden = true;
      reject.setAttribute("aria-expanded", "false");
      reason.removeAttribute("aria-invalid");
      reject.focus();
    });
    reason.addEventListener("input", () => {
      reason.removeAttribute("aria-invalid");
      reasonError.hidden = true;
    });
    rejectionActions.append(cancel,
      reviewButton("Confirmar rejeição", "danger-action", () => action(() => decide(false))));
    rejectPanel.append(reasonLabel, reason, reasonError, rejectionActions);
    approve = reviewButton("Aprovar entregador", "", () => action(() => decide(true)));
    approve.disabled = true;
    {
      const guidance = node("p", "A aprovação fica em pausa enquanto as pré-visualizações dos documentos não estiverem disponíveis.");
      guidance.id = "driver-approval-requirements";
      guidance.className = "driver-review-guidance";
      approve.setAttribute("aria-describedby", guidance.id);
      decision.append(guidance);
    }
    const actions = node("div");
    actions.className = "driver-decision-actions";
    actions.append(reject, approve);
    decision.append(actions, rejectPanel);
    root.append(decision);
  }
  $("fields").replaceChildren(root);
  const authorization = authorizationVersion;
  const stillActive = () => active() && authorization === authorizationVersion;
  if (pageControls.size) void (async () => {
    try {
      const prepared = checked(await client.rpc("admin_driver_document_previews", {p_driver_id:driver.id || row.id}));
      if (!stillActive()) return;
      const ready = new Set();
      for (const entry of (Array.isArray(prepared) ? prepared : [])) {
        const control = pageControls.get(entry.document_kind);
        if (!control || !Array.isArray(entry.page_paths) || !entry.page_paths.length || entry.page_paths.length > 8) continue;
        if (entry.page_paths.some(path => typeof path !== "string" || !path.endsWith(".png"))) continue;
        ready.add(entry.document_kind);
        const openPages = reviewButton("Ver pré-visualização", "secondary", () => action(async () => {
          if (!stillActive()) return;
          const pages = [];
          for (const path of entry.page_paths) {
            const signed = checked(await client.storage.from("driver-document-previews").createSignedUrl(path, 45));
            if (!stillActive()) return;
            const href = new URL(signed.signedUrl);
            if (href.protocol !== "https:" || href.origin !== new URL(config.url).origin ||
                !href.pathname.startsWith("/storage/v1/object/sign/driver-document-previews/")) throw new Error("invalid_preview");
            const image = node("img");
            image.alt = `Pré-visualização, página ${pages.length+1}`;
            image.style.maxWidth = "100%";
            image.referrerPolicy = "no-referrer";
            image.src = href.href;
            pages.push(image);
          }
          const close = reviewButton("Fechar pré-visualização", "secondary", () => control.replaceChildren(openPages));
          control.replaceChildren(close,...pages);
          close.focus();
        }));
        control.replaceChildren(openPages);
      }
      approvalAvailable = ready.size === driverDocuments.length;
      if (approve && driver.training_completed && submittedCount === driverDocuments.length && approvalAvailable) {
        approve.disabled = false;
        const note = root.querySelector("#driver-approval-requirements");
        if (note) note.textContent = "Confirme a legibilidade e os dados em cada pré-visualização antes de aprovar.";
      }
    } catch {
      if (stillActive()) for (const control of pageControls.values()) control.textContent = "Pré-visualização indisponível";
    }
  })();
}

async function orderNames(order, row) {
  const ids = [...new Set([order.customer_id, order.driver_id].filter(Boolean))];
  const optional = async (query, fallback) => {
    try { return checked(await query) ?? fallback; } catch { return fallback; }
  };
  const [people, product, zone] = await Promise.all([
    ids.length ? optional(client.from("profiles").select("id,name").in("id", ids), []) : [],
    row.product_name && row.product_id === order.product_id ? {name: row.product_name}
      : order.product_id ? optional(client.from("products").select("name").eq("id", order.product_id).single(), null) : null,
    row.zone_name && row.zone_id === order.zone_id ? {name: row.zone_name}
      : order.zone_id ? optional(client.from("zones").select("name").eq("id", order.zone_id).single(), null) : null,
  ]);
  const named = (id) => cleanText(people.find((person) => person.id === id)?.name);
  return {customer: named(order.customer_id) || "Nome não disponível",
    driver: order.driver_id ? named(order.driver_id) || "Nome não disponível" : "Sem entregador atribuído",
    product: cleanText(product?.name), zone: cleanText(zone?.name) || "Zona não disponível"};
}
function orderPanel(title, css) {
  const section = node("section");
  section.className = `order-panel ${css}`;
  section.append(node("h3", title));
  return section;
}
function renderOrderReview(order, timeline, names, supportTicket) {
  openDialog(`Pedido #${orderReference(order.id)}`, "order-review");
  const root = node("div");
  root.className = "order-review-body";
  const summary = node("section");
  summary.className = "order-summary";
  const item = node("div");
  item.append(orderStatus(order.status), node("h3", orderItems(order.quantity, names.product)),
    node("p", `${names.zone} · Criado ${formatTime(order.created_at)}`));
  const total = node("div");
  total.className = "order-total";
  total.append(node("small", "Total do pedido"), node("strong", money(order.total)));
  summary.append(item, total);
  root.append(summary);
  if (supportTicket) {
    const back = tableAction("Voltar ao atendimento", () => openSupportTicket(supportTicket.id));
    back.classList.add("order-back");
    root.append(back);
    appendSupportRequeue(order, supportTicket, root);
  }
  const delivery = orderPanel("Entrega", "order-delivery");
  const facts = node("dl");
  facts.className = "order-facts";
  driverFact(facts, "Cliente", names.customer);
  driverFact(facts, "Entregador", names.driver);
  const address = readableAddress(order.address);
  const addressGroup = node("div");
  addressGroup.className = "order-address";
  const description = node("dd");
  if (address.label) description.append(node("small", address.label));
  description.append(node("strong", address.street || (address.label || address.reference ? "Rua não indicada" : "Morada não disponível")));
  if (address.reference) description.append(node("small", `Ponto de referência: ${address.reference}`));
  addressGroup.append(node("dt", "Morada de entrega"), description);
  facts.append(addressGroup);
  delivery.append(facts);
  const payment = orderPanel("Pagamento", "order-payment");
  const charges = node("dl");
  charges.className = "order-charges";
  driverFact(charges, "Método", supportLabel(paymentLabels, order.payment_method) === "—" ? "Não indicado" : paymentLabels[order.payment_method]);
  driverFact(charges, "Gás por botija", money(order.gas_price));
  driverFact(charges, "Taxa de entrega", money(order.delivery_fee));
  payment.append(charges);
  root.append(delivery, payment);
  const progress = orderPanel("Linha do tempo", "order-progress");
  const list = node("ol");
  list.className = "order-timeline";
  const eventLabels = {created: "Pedido criado", assigned: "Entregador atribuído", requeued: "Devolvido à procura", buying: "Em recolha", on_the_way: "Saiu para entrega", delivered: "Entregue", cancelled: "Cancelado", out_of_stock: "Sem stock"};
  const events = [...(timeline || [])];
  for (const [event, created_at] of [["created", order.created_at], ["assigned", order.accepted_at], ["delivered", order.delivered_at]]) {
    if (created_at && !events.some((entry) => entry.event === event)) events.push({event, created_at});
  }
  events.sort((a,b) => Date.parse(a.created_at) - Date.parse(b.created_at)).forEach((event) => {
    const li = node("li");
    li.append(node("strong", Object.hasOwn(eventLabels, event.event) ? eventLabels[event.event] : "Actualização do pedido"), orderTime(event.created_at));
    list.append(li);
  });
  progress.append(events.length ? list : node("p", "Sem eventos com horário registado."));
  root.append(progress);
  const chat = node("details");
  chat.className = "order-disclosure";
  chat.append(node("summary", "Histórico da conversa do pedido"));
  appendOrderConversation(order.id, chat);
  chat.querySelector("h3").classList.add("visually-hidden");
  root.append(chat);
  const technical = node("details");
  technical.className = "order-disclosure";
  technical.append(node("summary", "Identificador completo"));
  const identifier = node("code", order.id);
  technical.append(identifier);
  root.append(technical);
  $("fields").replaceChildren(root);
  $("dialog").scrollTop = 0;
}

function appendSuspensionControls(row) {
  const blocked = row.state === "blocked";
  const panel = node(blocked ? "details" : "section");
  panel.className = "account-suspension-panel";
  panel.append(node(blocked ? "summary" : "h3", blocked ? "Publicar ou actualizar o motivo da suspensão" : "Suspender conta"));
  const info = node("p", "A conta perde o acesso à plataforma. O utilizador apenas vê o motivo público e pode contestar junto da equipa de apoio.");
  const reasonLabel = node("label", "Motivo interno (visível só à equipa)");
  const reason = node("input");
  reason.maxLength = 500;
  reasonLabel.append(reason);
  const categoryLabel = node("label", "Categoria da suspensão");
  const category = node("select");
  for (const [value, text] of [["", "Escolhe uma categoria"], ["terms", "Violação dos Termos de Utilização"],
    ["security", "Segurança da conta"], ["other", "Outro motivo"]]) category.add(new Option(text, value));
  categoryLabel.append(category);
  const publicLabel = node("label", "Motivo apresentado ao utilizador");
  const publicReason = node("textarea");
  publicReason.rows = 2;
  publicReason.maxLength = 500;
  publicReason.setAttribute("aria-describedby", "suspension-public-hint");
  publicLabel.append(publicReason);
  const hint = node("small", "Este texto aparece na conta suspensa. Não inclua notas internas nem dados de outras pessoas.");
  hint.id = "suspension-public-hint";
  const control = reviewButton(blocked ? "Publicar motivo" : "Bloquear", blocked ? "secondary" : "danger-action", () => action(async () => {
    const fields = [
      [reason, "Indique o motivo interno da suspensão."],
      [category, "Escolha a categoria da suspensão."],
      [publicReason, "Escreva o motivo que será apresentado ao utilizador."],
    ];
    for (const [input, message] of fields) {
      if (!input.value.trim()) { notify(message); input.focus(); return; }
    }
    if (!confirm(blocked ? "Publicar este motivo para a conta suspensa?" : "Suspender esta conta e publicar o motivo indicado?")) return;
    if (checked(await client.rpc("admin_suspend_account", {
      p_user_id: row.id, p_internal_reason: reason.value.trim(),
      p_category: category.value, p_public_reason: publicReason.value.trim(),
    })) !== true) throw new Error("access_not_updated");
    $("dialog").close();
    await load();
    notify(blocked ? "Motivo publicado." : "Acesso actualizado.");
  }));
  panel.append(info, reasonLabel, categoryLabel, publicLabel, hint, control);
  $("fields").append(panel);
  if (!blocked) return;
  const motive = field("block_reason", "Motivo do desbloqueio", "");
  motive.maxLength = 500;
  detailButton("Desbloquear", async () => {
    const reason = motive.value.trim();
    if (!reason) { notify("Indique o motivo da alteração de acesso."); motive.focus(); return; }
    if (!confirm("Desbloquear esta conta?")) return;
    if (checked(await client.rpc("admin_manage_user", {p_user_id: row.id,
      p_action: "unblock", p_reason: reason})) !== true) throw new Error("access_not_updated");
    $("dialog").close();
    await load();
    notify("Acesso actualizado.");
  }, "secondary");
}

function appendPermanentRemoval(row) {
  if (row.state !== "blocked" || row.role === "admin" || row.id === currentUser?.id) return;
  const panel = node("details");
  panel.className = "account-suspension-panel account-removal-panel";
  const summary = node("summary", "Eliminar definitivamente");
  const explanation = node("p", "Esta acção é irreversível. Elimina o acesso, perfil, moradas guardadas, mensagens individuais e atendimentos encerrados. O registo administrativo permanece. Pedidos e ficheiros não são apagados por aqui.");
  const status = node("p");
  status.setAttribute("role", "status");
  status.textContent = "Verifique se a conta pode ser eliminada.";
  const statuses = {
    protected: "Não é possível eliminar uma conta de administrador.",
    unavailable: "A conta já não está disponível. Actualize a lista.",
    suspend_first: "Suspenda a conta antes de pedir a eliminação.",
    orders: "Esta conta tem histórico de pedidos ou entregas. A eliminação foi impedida para proteger o histórico.",
    open_support: "Há atendimentos em aberto. Conclua-os antes de eliminar a conta.",
    files: "Existem ficheiros ou carregamentos ligados a esta conta. Reveja-os no Storage antes de tentar novamente.",
  };
  const prompt = `ELIMINAR ${row.id.slice(-8).toUpperCase()}`;
  const form = node("div");
  form.hidden = true;
  const reasonLabel = node("label", "Motivo da eliminação definitiva");
  const reason = node("textarea");
  reason.rows = 2;
  reason.maxLength = 500;
  reasonLabel.append(reason);
  const confirmationLabel = node("label", `Escreva ${prompt} para confirmar`);
  const confirmation = node("input");
  confirmation.autocomplete = "off";
  confirmation.spellcheck = false;
  confirmationLabel.append(confirmation);
  const erase = reviewButton("Confirmar eliminação definitiva", "danger-action", () => action(async () => {
    if (confirmation.value !== prompt || !reason.value.trim()) return;
    erase.disabled = true;
    try {
      const result = checked(await client.rpc("admin_delete_account_permanently", {
        p_user_id: row.id, p_confirmation: confirmation.value, p_reason: reason.value.trim(),
      }));
      if (result !== "deleted") { renderStatus(result); return; }
      $("dialog").close();
      await load();
      notify("Conta eliminada definitivamente.");
    } finally { validate(); }
  }));
  const validate = () => { erase.disabled = confirmation.value !== prompt || !reason.value.trim(); };
  const renderStatus = (value) => {
    form.hidden = value !== "ready";
    status.textContent = value === "ready" ? "Conta elegível. Confirme a referência e indique o motivo." :
      (statuses[value] || "Não foi possível confirmar se esta conta pode ser eliminada.");
  };
  for (const input of [reason, confirmation]) input.addEventListener("input", validate);
  validate();
  const check = reviewButton("Verificar elegibilidade", "secondary", () => action(async () => {
    form.hidden = true;
    confirmation.value = "";
    validate();
    status.textContent = "A verificar pedidos, apoio e ficheiros…";
    try {
      renderStatus(checked(await client.rpc("admin_account_deletion_status", {p_user_id: row.id})));
    } catch (_) {
      renderStatus(null);
    }
  }));
  form.append(reasonLabel, confirmationLabel, erase);
  panel.append(summary, explanation, check, status, form);
  $("fields").append(panel);
}

async function detail(row, view = tab, supportTicket = null) {
  if (!authorized) return;
  if (view === "products" || view === "zones") {
    editRecord(row);
    return;
  }
  if (view === "drivers") {
    const authorization = authorizationVersion;
    const [driver, profile] = await Promise.all([
      client.from("drivers")
        .select("id,plate,vehicle,identity_number,approval_status,rejection_reason,training_completed,doc_bi_path,doc_licence_path,doc_vehicle_path")
        .eq("id", row.id).single().then(checked),
      client.from("profiles").select("name,phone").eq("id", row.id).single().then(checked),
    ]);
    if (!authorized || authorization !== authorizationVersion) return;
    renderDriverReview(row, driver, profile);
  } else if (view === "profiles") {
    const detail = checked(await client.rpc("admin_account_detail", {p_user_id: row.id}));
    if (!authorized) return;
    openDialog(row.name || "Conta");
    detailLine("Identificador", row.id);
    detailLine("Email", row.email);
    detailLine("Telefone", row.phone);
    detailLine("Perfil", display(row.role, "role"));
    detailLine("Estado", display(row.state, "state"));
    detailLine("Último acesso", row.last_sign_in_at ? formatTime(row.last_sign_in_at) : "Sem registo");
    if (row.id !== currentUser?.id && row.role !== "admin") appendSuspensionControls(row);
    $("fields").append(node("h3", "Histórico administrativo recente"));
    const audit = node("ol");
    audit.className = "event-list";
    const auditLabel = {approve_driver: "Entregador aprovado", reject_driver: "Cadastro rejeitado",
      block_user: "Conta bloqueada", publish_suspension_notice: "Motivo de suspensão publicado", unblock_user: "Conta desbloqueada", update_catalog: "Catálogo actualizado", send_message: "Mensagem enviada", delete_user: "Conta eliminada"};
    for (const event of [...(detail.audit || [])].sort((a,b) => Date.parse(b.created_at) - Date.parse(a.created_at))) {
      const li = node("li");
      li.append(node("strong", auditLabel[event.action] || event.action),
        node("p", [formatTime(event.created_at), event.admin_id && `Admin: ${event.admin_id}`, event.reason].filter(Boolean).join(" · ")));
      audit.append(li);
    }
    if (!audit.children.length) audit.append(node("li", "Sem acções registadas."));
    $("fields").append(audit, node("h3", "Mensagens individuais"));
    const history = node("ol");
    history.className = "event-list messages-history";
    const renderMessages = (messages) => {
      history.replaceChildren();
      for (const msg of [...(messages || [])].sort((a,b) => Date.parse(a.created_at) - Date.parse(b.created_at))) {
        const li = node("li");
        li.append(node("p", msg.body),
          node("small", msg.read_at ? `Lida: ${formatTime(msg.read_at)} · Enviada: ${formatTime(msg.created_at)}`
            : `Enviada: ${formatTime(msg.created_at)}`));
        history.append(li);
      }
      if (!history.children.length) history.append(node("li", "Sem mensagens."));
    };
    renderMessages(detail.messages);
    $("fields").append(history);
    appendPermanentRemoval(row);
    if (row.state === "blocked" || !["customer", "driver"].includes(row.role)) {
      $("fields").append(node("p", "Só é possível enviar mensagens a clientes e entregadores não bloqueados."));
      return;
    }
    const wrapper = node("label", "Nova mensagem no app");
    const body = node("textarea");
    body.name = "body";
    body.rows = 4;
    body.maxLength = 2000;
    body.required = true;
    wrapper.append(body);
    $("fields").append(wrapper);
    detailButton("Enviar mensagem", async () => {
      const content = body.value.trim();
      if (!content) { notify("Escreva uma mensagem antes de enviar."); body.focus(); return; }
      checked(await client.rpc("admin_send_message", {p_user_id: row.id, p_body: content}));
      body.value = "";
      notify("Mensagem enviada.");
      const latest = await client.rpc("admin_account_detail", {p_user_id: row.id});
      if (!latest.error && authorized) renderMessages(latest.data.messages);
      else if (authorized) notify("Mensagem enviada. Feche e volte a abrir para actualizar o histórico.");
    });
  } else {
    const version = authorizationVersion;
    const [order, timeline] = await Promise.all([
      client
        .from("orders")
        .select(
          "id,customer_id,driver_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,payment_method,status,created_at,accepted_at,delivered_at",
        )
        .eq("id", row.id)
        .single().then(checked),
      client.rpc("admin_order_timeline", {p_order_id: row.id}).then(checked),
    ]);
    if (!authorized || version !== authorizationVersion) return;
    const names = await orderNames(order, row);
    if (!authorized || version !== authorizationVersion) return;
    renderOrderReview(order, timeline, names, supportTicket);
    return order;
  }
}
$("export").onclick = () => {
  if (!authorized || !rows.length || !sections[tab]) return;
  const columns = tab === "profiles" ? ["id", "name", "phone", "role", "state"] : sections[tab].columns;
  const escape = (value) =>
    '"' +
    String(value ?? "")
      .replace(/^[=+@\-\t\r]/, "'$&")
      .replaceAll('"', '""') +
    '"';
  const csv = [columns, ...rows.map((row) => columns.map((key) => row[key]))]
    .map((row) => row.map(escape).join(","))
    .join("\r\n");
  const url = URL.createObjectURL(
    new Blob(["\ufeff", csv], { type: "text/csv;charset=utf-8" }),
  );
  const link = node("a");
  link.href = url;
  link.download = `maisgas-${tab}-pagina-${page + 1}.csv`;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
};
let factorId = null;
action(async () => {
  const session = checked(await client.auth.getSession());
  if (googleReturnAttempt) {
    const cleanUrl = new URL(window.location.href);
    for (const key of ["code", ...googleErrorKeys]) cleanUrl.searchParams.delete(key);
    if (fragmentHasError) cleanUrl.hash = "";
    window.history.replaceState(window.history.state, "", cleanUrl);
  }
  if (session.session) {
    await authenticate();
  } else if (googleReturnAttempt) {
    notify("A entrada com Google não foi concluída. Tente novamente ou use a palavra-passe do +Gás.");
  }
});
async function showMfa() {
  authorized = false;
  $('app').hidden = true;
  $('login').hidden = true;
  $('mfa').hidden = false;
  const factors = checked(await client.auth.mfa.listFactors());
  const verified = factors.totp.find(factor => factor.status === 'verified');
  factorId = verified?.id || null;
  $('mfa-enroll').hidden = Boolean(verified);
  $('mfa-help').textContent = verified
    ? 'Introduza o código da sua aplicação autenticadora.'
    : 'Configure uma aplicação autenticadora no seu telefone. Guarde o acesso a essa aplicação para as próximas entradas.';
}
$('mfa-enroll').onclick = () => action(async () => {
  const factors = checked(await client.auth.mfa.listFactors());
  for (const factor of factors.all.filter(f => f.factor_type === 'totp' && f.status === 'unverified')) {
    checked(await client.auth.mfa.unenroll({factorId:factor.id}));
  }
  const enrollment = checked(await client.auth.mfa.enroll({factorType:'totp',friendlyName:'Administração +Gás'}));
  factorId = enrollment.id;
  $('mfa-qr').src = enrollment.totp.qr_code;
  $('mfa-qr').hidden = false;
  $('mfa-enroll').hidden = true;
  $('mfa-help').textContent = 'Na aplicação autenticadora do telefone, leia este QR. Depois introduza o código de seis dígitos.';
});
$('mfa-form').onsubmit = event => {
  event.preventDefault();
  action(async () => {
    if (!factorId) { notify('Configure primeiro o autenticador.'); return; }
    const result = await client.auth.mfa.challengeAndVerify({factorId,code:$('mfa-code').value.trim()});
    if (result.error) { notify('Código inválido ou expirado. Introduza o código actual.'); return; }
    await authenticate();
  });
};
$('mfa-logout').onclick = () => action(async () => {
  checked(await client.auth.signOut({scope:'local'}));
  hideApp();
});
