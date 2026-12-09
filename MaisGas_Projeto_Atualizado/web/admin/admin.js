"use strict";
const $ = (id) => document.getElementById(id);
const config = window.MAISGAS_ADMIN_CONFIG;
const client = window.supabase.createClient(config.url, config.publishableKey, {
  auth: { storage: sessionStorage, storageKey: "maisgas-admin-auth" },
});
const labels = {
  pending: "Pendente",
  approved: "Aprovado",
  rejected: "Rejeitado",
  searching: "À procura",
  accepted: "Aceite",
  buying: "Em recolha",
  on_the_way: "A caminho",
  delivered: "Entregue",
  cancelled: "Cancelado",
  customer: "Cliente",
  driver: "Entregador",
  admin: "Admin",
  car: "Carro",
  van: "Carrinha",
  tricycle: "Triciclo",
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
  complaint: "Reclamação", other: "Outro assunto",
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
      "Identificador",
      "Matrícula",
      "Veículo",
      "Aprovação",
      "Online",
      "Instrução concluída",
      "Cadastro",
    ],
    search: "plate",
    filters: ["pending", "approved", "rejected"],
    filter: "approval_status",
  },
  orders: {
    title: "Pedidos",
    columns: ["id", "status", "item_summary", "total", "zone_name", "created_at"],
    headers: ["Pedido", "Estado", "Itens", "Total (Kz)", "Zona", "Criado em"],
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
      "Activa",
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
function hideApp() {
  authorized = false;
  authorizationVersion++;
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
  const permitted = await client.rpc("admin_panel_allowed");
  if (version !== authorizationVersion) return;
  if (permitted.error || permitted.data !== true) {
    await client.auth.signOut({ scope: "local" });
    hideApp();
    notify("Esta conta não tem acesso à administração.");
    return;
  }
  currentUser = user;
  authorized = true;
  $("login").hidden = true;
  $("app").hidden = false;
  $("identity").textContent = user.email;
  await selectTab("overview", {}, false);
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
  $("title").textContent = tab === "support" ? "Apoio ao cliente" : sections[tab]?.title || "Visão geral";
  document.querySelectorAll("[data-tab]").forEach((button) => {
    const selected = button.dataset.tab === tab;
    button.classList.toggle("selected", selected);
    if (selected) button.setAttribute("aria-current", "page");
    else button.removeAttribute("aria-current");
  });
  $("overview").hidden = tab !== "overview";
  $("records").hidden = tab === "overview" || tab === "support";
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
  $("search").placeholder = tab === "orders" ? "ID completo do pedido"
    : tab === "drivers" ? "Pesquisar matrícula"
    : tab === "profiles" ? "Nome, email, telefone ou ID" : "Pesquisar nome";
  return invoke ? action(load) : load();
}
document.querySelectorAll("[data-tab]").forEach((button) => {
  button.onclick = () => { if (!saving) selectTab(button.dataset.tab); };
});
$("all-orders").onclick = () => { if (!saving) selectTab("orders"); };
$("refresh").onclick = () => action(load);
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
  if (value === "blocked") chip.classList.add("badge-danger");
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
function orderSummary(row) {
  return {...row,
    zone_name: row.zone_name || row.zone_id,
    item_summary: row.quantity == null ? "—" : `${row.quantity} × ${row.product_name || row.product_id || "botija(s)"}`,
  };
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
    const status = node("td"); status.append(statusCell(order.status));
    const cell = node("td"); cell.append(tableAction("Ver detalhes", () => detail(order, "orders")));
    tr.append(node("td", order.id), status, node("td", order.zone_name || "—"),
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
    if (search && !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(search)) {
      notify("Introduza o identificador completo do pedido.");
      return;
    }
    const zone = $("filter-zone").value;
    const [listing, zoneOptions] = await Promise.all([
      orderList({p_queue: $("queue").value || null, p_status: $("filter").value || null,
        p_zone: zone || null, p_search: search || null, p_offset: page * pageSize, p_limit: pageSize}).then(checked),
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
  const head = node("tr");
  for (const name of [...section.headers, "Acções"]) {
    const th = node("th", name); th.scope = "col"; head.append(th);
  }
  $("thead").replaceChildren(head);
  $("tbody").replaceChildren(...rows.map((row) => {
    const tr = node("tr");
    for (const key of section.columns) {
      const td = node("td");
      if (["status", "state", "approval_status"].includes(key)) td.append(statusCell(row[key]));
      else td.textContent = display(row[key], key);
      tr.append(td);
    }
    const td = node("td");
    const view = tab;
    td.append(tableAction(["products", "zones"].includes(view) ? "Editar" : "Ver detalhes", () => detail(row, view)));
    tr.append(td);
    return tr;
  }));
  if (!rows.length) $("tbody").append(blankRow("Nenhum registo encontrado.", section.columns.length + 1));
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
  if (tab === "overview") await showOverview(version);
  else if (tab === "support") await showSupport(version);
  else await showRecords(version);
  if (version === generation && authorized) $("updated").textContent = `Actualizado: ${formatTime(Date.now())} (Angola)`;
}
function openDialog(title) {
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
  field("active", "Activo", row.active ?? false, "checkbox");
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
function appendOrderConversation(orderId) {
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
  $("fields").append(section);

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
function appendSupportRequeue(order, ticket) {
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
  $("fields").append(section);
}
async function safeDriverDocumentBlob(file) {
  if (!(file instanceof Blob) || !file.size || file.size > 5 * 1024 * 1024) throw new Error("invalid document");
  const bytes = new Uint8Array(await file.slice(0, 12).arrayBuffer());
  const starts = (offset, signature) => signature.every((value, index) => bytes[offset + index] === value);
  const type = starts(0, [255, 216, 255]) ? "image/jpeg"
    : starts(0, [137, 80, 78, 71, 13, 10, 26, 10]) ? "image/png"
    : (starts(0, [82, 73, 70, 70]) && starts(8, [87, 69, 66, 80])) ? "image/webp" : null;
  if (!type) throw new Error("invalid document image");
  // Always render as an image. Never open an untrusted document in a new page.
  return new Blob([file], {type});
}
async function detail(row, view = tab, supportTicket = null) {
  if (!authorized) return;
  if (view === "products" || view === "zones") {
    editRecord(row);
    return;
  }
  if (view === "drivers") {
    const version = authorizationVersion;
    const [driverResponse, profileResponse, verificationResponse] = await Promise.all([
      client.from("drivers").select(
        "id,plate,vehicle,approval_status,rejection_reason,training_completed",
      ).eq("id", row.id).single(),
      client.from("profiles").select("name,phone").eq("id", row.id).single(),
      row.approval_status === "pending" ? client.rpc("admin_driver_verification", {p_id: row.id}) : null,
    ]);
    const driver = checked(driverResponse);
    const profile = checked(profileResponse);
    if (!authorized || authorizationVersion !== version) return;
    const verification = verificationResponse && !verificationResponse.error
      ? verificationResponse.data : null;
    openDialog(profile.name || "Entregador");
    detailLine("Telefone", profile.phone);
    detailLine("Matrícula", driver.plate);
    detailLine("Veículo", display(driver.vehicle, "vehicle"));
    detailLine("Aprovação", display(driver.approval_status, "approval_status"));
    detailLine("Motivo", driver.rejection_reason);

    if (driver.approval_status === "pending") {
      const section = node("section");
      section.className = "driver-document-review";
      $("fields").append(section);
      const current = () => authorized && version === authorizationVersion &&
        $("dialog").open && section.isConnected;
      const opened = new Set();
      const required = [
        ["bi", "Bilhete de identidade"],
        ...(["car", "van"].includes(driver.vehicle) ? [["licence", "Carta de condução"]] : []),
        ["vehicle", "Documento do veículo"],
      ];
      const confirmReview = document.createElement("input");
      confirmReview.type = "checkbox";
      let approve;
      const sync = () => {
        confirmReview.disabled = !required.every(([kind]) => opened.has(kind));
        if (approve) approve.disabled = confirmReview.disabled || !confirmReview.checked;
      };
      if (verification) {
        const [year, month, day] = String(verification.birth_date || "").split("-");
        detailLine("Data de nascimento declarada", day && month && year ? [day, month, year].join("/") : "—");
        section.append(node("p", "Confirme que o BI corresponde à pessoa e à data declarada. A consulta dos documentos fica registada. Não descarregue nem partilhe cópias."));
        for (const [kind, label] of required) {
          const item = node("div");
          const button = node("button", `Consultar ${label}`);
          button.type = "button";
          const preview = node("div");
          item.append(button, preview);
          section.append(item);
          button.onclick = () => action(async () => {
            if (!current()) return;
            button.disabled = true;
            confirmReview.checked = false;
            opened.delete(kind);
            sync();
            try {
              preview.textContent = "A abrir documento…";
              const path = checked(await client.rpc("admin_access_driver_document", {
                p_id: row.id, p_revision: verification.revision, p_kind: kind,
              }));
              if (!current()) return;
              const session = checked(await client.auth.getSession()).session;
              if (!session || !current()) return;
              const encoded = path.split("/").map(encodeURIComponent).join("/");
              const response = await fetch(
                `${config.url}/storage/v1/object/authenticated/driver-verification-private/${encoded}`,
                {headers: {apikey: config.publishableKey, Authorization: `Bearer ${session.access_token}`},
                  cache: "no-store", redirect: "error"},
              );
              if (!response.ok) throw new Error("document unavailable");
              const file = await response.blob();
              if (!current()) return;
              const image = node("img");
              image.alt = label;
              const thumbnail = await safeDriverDocumentBlob(file);
              if (!current()) return;
              const url = URL.createObjectURL(thumbnail);
              image.onload = () => {
                URL.revokeObjectURL(url);
                if (!current()) return;
                opened.add(kind);
                sync();
              };
              image.onerror = () => {
                URL.revokeObjectURL(url);
                if (current()) preview.textContent = "Não foi possível mostrar a fotografia.";
              };
              image.src = url;
              preview.replaceChildren(image);
            } catch (_) {
              if (current()) preview.textContent = "Não foi possível consultar este documento. Tente novamente.";
            } finally {
              if (current()) button.disabled = false;
            }
          });
        }
        const declaration = node("label");
        declaration.append(confirmReview, document.createTextNode(
          " Verifiquei os documentos obrigatórios e confirmei a identidade e a idade mínima de 18 anos.",
        ));
        section.append(declaration);
        approve = node("button", "Aprovar");
        approve.type = "button";
        approve.onclick = () => action(async () => {
          if (!current() || approve.disabled || !confirm("Aprovar este cadastro verificado?")) return;
          await finish(checked(await client.rpc("admin_approve_verified_driver", {
            p_id: row.id, p_revision: verification.revision, p_confirmed: true,
          })));
        });
        confirmReview.onchange = sync;
        sync();
        section.append(approve);
      } else {
        section.append(node("p", "Não é possível aprovar este cadastro sem os documentos e a data de nascimento confirmados pelo novo fluxo."));
      }

      const reasonField = field("reason", "Motivo da rejeição", "");
      reasonField.required = false;
      reasonField.maxLength = 1000;
      const finish = async (updated) => {
        if (updated !== true) throw new Error("changed");
        if (!current()) return;
        $("dialog").close();
        await load();
        notify("Decisão guardada.");
      };
      detailButton("Rejeitar", async () => {
        const reason = reasonField.value.trim();
        if (!current()) return;
        if (!reason) {
          notify("Indique o motivo da rejeição.");
          return;
        }
        if (!confirm("Confirmar rejeição do cadastro?")) return;
        await finish(checked(await client.rpc("admin_review_driver", {
          p_id: row.id, p_approved: false, p_reason: reason,
        })));
      }, "danger-action");
    }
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
    if (row.id !== currentUser?.id) {
      const blocked = row.state === "blocked";
      const motive = field("block_reason", blocked ? "Motivo do desbloqueio" : "Motivo do bloqueio", "");
      motive.maxLength = 500;
      detailButton(blocked ? "Desbloquear" : "Bloquear", async () => {
        const reason = motive.value.trim();
        if (!reason) { notify("Indique o motivo da alteração de acesso."); motive.focus(); return; }
        if (!confirm(blocked ? "Desbloquear esta conta?" : "Bloquear esta conta?")) return;
        if (checked(await client.rpc("admin_manage_user", {p_user_id: row.id,
          p_action: blocked ? "unblock" : "block", p_reason: reason})) !== true) {
          throw new Error("access_not_updated");
        }
        $("dialog").close();
        await load();
        notify("Acesso actualizado.");
      }, blocked ? "secondary" : "danger-action");
    }
    $("fields").append(node("h3", "Histórico administrativo recente"));
    const audit = node("ol");
    audit.className = "event-list";
    const auditLabel = {approve_driver: "Entregador aprovado", reject_driver: "Cadastro rejeitado",
      block_user: "Conta bloqueada", unblock_user: "Conta desbloqueada", update_catalog: "Catálogo actualizado", send_message: "Mensagem enviada", delete_user: "Conta eliminada"};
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
    openDialog("Detalhes do pedido");
    const names = {
      id: "Pedido",
      customer_id: "Cliente",
      driver_id: "Entregador",
      product_id: "Produto",
      quantity: "Quantidade",
      zone_id: "Zona",
      address: "Morada",
      gas_price: "Preço do gás",
      delivery_fee: "Taxa de entrega",
      total: "Total em Kz",
      payment_method: "Pagamento",
      status: "Estado",
      created_at: "Criado",
      accepted_at: "Aceite",
      delivered_at: "Entregue",
    };
    const title = node("h3", "Linha do tempo");
    const list = node("ol");
    list.className = "event-list timeline";
    const eventLabels = {created: "Pedido criado", assigned: "Entregador atribuído", requeued: "Devolvido à procura", buying: "Em recolha", on_the_way: "Saiu para entrega", delivered: "Entregue", cancelled: "Cancelado", out_of_stock: "Sem stock"};
    for (const event of [...(timeline || [])].sort((a,b) => Date.parse(a.created_at) - Date.parse(b.created_at))) {
      const li = node("li"); li.append(node("strong", eventLabels[event.event] || event.event), node("p", formatTime(event.created_at))); list.append(li);
    }
    if (!list.children.length) list.append(node("li", "Sem eventos com horário registado."));
    $("fields").append(title, list);
    if (supportTicket) {
      $("fields").append(tableAction("Voltar ao atendimento", () => openSupportTicket(supportTicket.id)));
      appendSupportRequeue(order, supportTicket);
    }
    appendOrderConversation(order.id);
    $("fields").append(node("h3", "Dados do pedido"));
    for (const [key, value] of Object.entries(order))
      detailLine(
        names[key],
        typeof value === "object" && value !== null
          ? JSON.stringify(value)
          : display(value, key),
      );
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
action(async () => {
  const session = checked(await client.auth.getSession());
  if (session.session) await authenticate();
});
