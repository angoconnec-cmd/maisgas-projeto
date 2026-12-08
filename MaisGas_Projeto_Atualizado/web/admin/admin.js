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
};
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
    columns: ["id", "status", "quantity", "total", "zone_id", "created_at"],
    headers: [
      "Pedido",
      "Estado",
      "Quantidade",
      "Total (Kz)",
      "Zona",
      "Criado em",
    ],
    search: "id",
    filters: [
      "searching",
      "accepted",
      "buying",
      "on_the_way",
      "delivered",
      "cancelled",
    ],
    filter: "status",
  },
  profiles: {
    title: "Contas",
    columns: ["id", "name", "phone", "role", "is_blocked", "created_at"],
    headers: [
      "Identificador",
      "Nome",
      "Telefone",
      "Tipo",
      "Bloqueada",
      "Criada em",
    ],
    search: "name",
    filters: ["customer", "driver"],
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
function notify(message) {
  $("message").textContent = message;
  $("message").hidden = false;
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
  if (key.endsWith("_at")) return new Date(value).toLocaleString("pt-PT");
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
  generation++;
  rows = [];
  $("app").hidden = true;
  $("login").hidden = false;
  $("tbody").replaceChildren();
  $("metrics").replaceChildren();
  $("fields").replaceChildren();
  $("dialog").close();
}
async function authenticate() {
  const user = checked(await client.auth.getUser())?.user;
  if (!user) {
    hideApp();
    return;
  }
  if (checked(await client.rpc("is_app_admin")) !== true) {
    await client.auth.signOut();
    hideApp();
    notify("Esta conta não tem acesso à administração.");
    return;
  }
  currentUser = user;
  authorized = true;
  $("login").hidden = true;
  $("app").hidden = false;
  $("identity").textContent = user.email;
  await load();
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
});
function selectTab(next) {
  tab = next;
  page = 0;
  $("search").value = "";
  $("title").textContent = sections[tab]?.title || "Visão geral";
  document
    .querySelectorAll("[data-tab]")
    .forEach((button) =>
      button.classList.toggle("selected", button.dataset.tab === tab),
    );
  $("overview").hidden = tab !== "overview";
  $("records").hidden = tab === "overview";
  $("filter").replaceChildren(new Option("Todos os estados", ""));
  for (const value of sections[tab]?.filters || [])
    $("filter").add(new Option(labels[value], value));
  $("filter").hidden = !sections[tab]?.filters.length;
  $("create").hidden = !["products", "zones"].includes(tab);
  $("search").placeholder =
    tab === "orders"
      ? "ID completo do pedido"
      : tab === "drivers"
        ? "Pesquisar matrícula"
        : "Pesquisar nome";
  action(load);
}
document.querySelectorAll("[data-tab]").forEach(
  (button) =>
    (button.onclick = () => {
      if (!saving) selectTab(button.dataset.tab);
    }),
);
$("review").onclick = () => selectTab("drivers");
$("refresh").onclick = () => action(load);
$("search-form").onsubmit = (event) => {
  event.preventDefault();
  page = 0;
  action(load);
};
$("filter").onchange = () => {
  page = 0;
  action(load);
};
$("previous").onclick = () => {
  if (!saving && page > 0) {
    page--;
    action(load);
  }
};
$("next").onclick = () => {
  if (!saving && (page + 1) * pageSize < total) {
    page++;
    action(load);
  }
};
async function load() {
  if (!authorized) return;
  const version = ++generation;
  $("message").hidden = true;
  if (tab === "overview") {
    const specs = [
      [
        "Pedidos",
        client.from("orders").select("id", { count: "exact", head: true }),
      ],
      [
        "Entregues",
        client
          .from("orders")
          .select("id", { count: "exact", head: true })
          .eq("status", "delivered"),
      ],
      [
        "Cadastros pendentes",
        client
          .from("drivers")
          .select("id", { count: "exact", head: true })
          .eq("approval_status", "pending"),
      ],
      [
        "Entregadores online",
        client
          .from("drivers")
          .select("id", { count: "exact", head: true })
          .eq("approval_status", "approved")
          .eq("online", true)
          .gte("last_seen_at", new Date(Date.now() - 90000).toISOString()),
      ],
      [
        "Contas",
        client
          .from("profiles")
          .select("id", { count: "exact", head: true })
          .is("deleted_at", null),
      ],
      [
        "Produtos activos",
        client
          .from("products")
          .select("id", { count: "exact", head: true })
          .eq("active", true),
      ],
    ];
    const results = await Promise.all(
      specs.map(async ([name, query]) => {
        const result = await query;
        checked(result);
        return [name, result.count];
      }),
    );
    if (version !== generation) return;
    $("metrics").replaceChildren(
      ...results.map(([name, count]) => {
        const card = node("div");
        card.className = "metric";
        card.append(node("span", name), node("strong", count));
        return card;
      }),
    );
  } else {
    const section = sections[tab];
    let query = client
      .from(tab)
      .select(section.columns.join(","), { count: "exact" })
      .order(tab === "products" || tab === "zones" ? "id" : "created_at", {
        ascending: false,
      })
      .range(page * pageSize, (page + 1) * pageSize - 1);
    if ($("filter").value) query = query.eq(section.filter, $("filter").value);
    const search = $("search").value.trim();
    if (search) {
      if (section.search === "id") {
        if (
          !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(
            search,
          )
        ) {
          notify("Introduza o identificador completo do pedido.");
          return;
        }
        query = query.eq("id", search);
      } else
        query = query.ilike(
          section.search,
          `%${search.replace(/[\\%_]/g, "\\$&")}%`,
        );
    }
    const result = await query;
    checked(result);
    if (version !== generation) return;
    rows = result.data;
    total = result.count;
    $("thead").replaceChildren();
    const head = node("tr");
    for (const name of [...section.headers, "Acções"])
      head.append(node("th", name));
    $("thead").append(head);
    $("tbody").replaceChildren();
    for (const row of rows) {
      const tr = node("tr");
      for (const key of section.columns)
        tr.append(node("td", display(row[key], key)));
      const cell = node("td");
      const button = node(
        "button",
        tab === "products" || tab === "zones" ? "Editar" : "Ver detalhes",
      );
      button.onclick = () => action(() => detail(row));
      cell.append(button);
      tr.append(cell);
      $("tbody").append(tr);
    }
    if (!rows.length) {
      const tr = node("tr"),
        td = node("td", "Nenhum registo encontrado.");
      td.colSpan = section.columns.length + 1;
      tr.append(td);
      $("tbody").append(tr);
    }
    $("count").textContent = `${total} registos`;
    $("page").textContent =
      `Página ${page + 1} de ${Math.max(1, Math.ceil(total / pageSize))}`;
    $("previous").disabled = page === 0;
    $("next").disabled = (page + 1) * pageSize >= total;
  }
  $("updated").textContent =
    `Actualizado às ${new Date().toLocaleTimeString("pt-PT")}`;
}
function openDialog(title) {
  $("dialog-title").textContent = title;
  $("fields").replaceChildren();
  saveAction = null;
  $("save").hidden = true;
  $("dialog").showModal();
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
function detailButton(label, callback) {
  const button = node("button", label);
  button.type = "button";
  button.onclick = () => action(callback);
  $("fields").append(button);
}
async function detail(row) {
  if (tab === "products" || tab === "zones") {
    editRecord(row);
    return;
  }
  if (tab === "drivers") {
    const driver = checked(
      await client
        .from("drivers")
        .select(
          "id,plate,vehicle,identity_number,approval_status,rejection_reason,training_completed,doc_bi_path,doc_licence_path,doc_vehicle_path",
        )
        .eq("id", row.id)
        .single(),
    );
    const profile = checked(
      await client
        .from("profiles")
        .select("name,phone")
        .eq("id", row.id)
        .single(),
    );
    openDialog(profile.name || "Entregador");
    detailLine("Telefone", profile.phone);
    detailLine("BI", driver.identity_number);
    detailLine("Matrícula", driver.plate);
    detailLine("Aprovação", display(driver.approval_status, "approval_status"));
    detailLine("Motivo", driver.rejection_reason);
    for (const [key, label] of [
      ["doc_bi_path", "Bilhete de identidade"],
      ["doc_licence_path", "Carta de condução"],
      ["doc_vehicle_path", "Documento do veículo"],
    ]) {
      if (!driver[key]) {
        detailLine(label, "Por enviar");
        continue;
      }
      detailButton(`Consultar ${label}`, async () => {
        const path = driver[key];
        const bucket = path.includes("/driver-docs/")
          ? "private-delivery-files"
          : "driver-docs";
        const result = checked(
          await client.storage.from(bucket).createSignedUrl(path, 60),
        );
        const link = node("a", `Abrir ${label} (válido durante 60 segundos)`);
        link.href = result.signedUrl;
        link.target = "_blank";
        link.rel = "noopener noreferrer";
        $("fields").append(node("p"));
        $("fields").append(link);
      });
    }
    if (driver.approval_status === "pending") {
      field("reason", "Motivo da rejeição", "").required = false;
      const decide = async (status) => {
        const reason = $("editor").elements.reason.value.trim();
        if (status === "rejected" && !reason) {
          notify("Indique o motivo da rejeição.");
          return;
        }
        if (
          status === "approved" &&
          (!driver.training_completed ||
            !driver.doc_bi_path ||
            !driver.doc_licence_path ||
            !driver.doc_vehicle_path)
        ) {
          notify(
            "O cadastro precisa dos documentos e das instruções concluídas.",
          );
          return;
        }
        if (
          !confirm(
            status === "approved"
              ? "Confirmar aprovação após verificar os documentos?"
              : "Confirmar rejeição do cadastro?",
          )
        )
          return;
        const result = await client.rpc("admin_review_driver", {
          p_id: row.id,
          p_approved: status === "approved",
          p_reason: reason || null,
        });
        if (checked(result) !== true) throw new Error("changed");
        $("dialog").close();
        await load();
        notify("Decisão guardada.");
      };
      detailButton("Aprovar", () => decide("approved"));
      detailButton("Rejeitar", () => decide("rejected"));
    }
  } else if (tab === "profiles") {
    openDialog(row.name || "Conta");
    detailLine("Identificador", row.id);
    detailLine("Telefone", row.phone);
    detailLine("Tipo", display(row.role, "role"));
    if (row.id !== currentUser.id)
      detailButton(row.is_blocked ? "Desbloquear" : "Bloquear", async () => {
        if (!confirm("Confirmar a alteração do acesso desta conta?")) return;
        checked(
          await client.rpc("admin_manage_user", {
            p_user_id: row.id,
            p_action: row.is_blocked ? "unblock" : "block",
          }),
        );
        $("dialog").close();
        await load();
        notify("Acesso actualizado.");
      });
  } else {
    const order = checked(
      await client
        .from("orders")
        .select(
          "id,customer_id,driver_id,product_id,quantity,zone_id,address,gas_price,delivery_fee,total,payment_method,status,created_at,accepted_at,delivered_at",
        )
        .eq("id", row.id)
        .single(),
    );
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
    for (const [key, value] of Object.entries(order))
      detailLine(
        names[key],
        typeof value === "object" && value !== null
          ? JSON.stringify(value)
          : display(value, key),
      );
  }
}
$("export").onclick = () => {
  const columns = sections[tab].columns;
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
