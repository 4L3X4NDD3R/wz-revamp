// Dev-only data for previewing the ODI terminal in a regular browser (?demo=odi).
// Act 0 documents, all unlocked, with the evidence images from web-app/odi-images.
import { enableOdiDemo, odiHandlers } from "./odiStore";

const H = odiHandlers;

type DemoDoc = {
  meta: [string, string, string, string, string, string];
  body: string;
  fragments?: Array<{ order: number; unlocked: boolean; title: string; text: string; image?: string }>;
};

type ActDoc = {
  id: number;
  code: string;
  title: string;
  classification: string;
  reliability: string;
  body: string;
  fragTitle: string;
  fragText: string;
  image: string;
};

const ACT: ActDoc[] = [
  {
    id: 1,
    code: "a0_plataforma_ok",
    title: "Cinta de la plataforma",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "Fotograma de la cinta K-4. La cuadrilla no tiene parche.",
    fragTitle: "Fotograma",
    fragText: "La cuadrilla de la cinta no tiene parche. El archivo viaja en el ultimo camion del convoy de generadores.",
    image: "a0_plataforma_ok.png",
  },
  {
    id: 2,
    code: "a0_plataforma_no",
    title: "Generadores",
    classification: "RESERVADO",
    reliability: "40",
    body: "Los generadores de la plataforma.",
    fragTitle: "Foto",
    fragText: "La columna que sale del puerto es la energia de la plataforma.",
    image: "a0_plataforma_no.png",
  },
  {
    id: 3,
    code: "a0_convoy_ok",
    title: "Cargas internas",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "El convoy llevaba cargas adentro.",
    fragTitle: "Fotograma",
    fragText: "Las cargas estaban adentro del camion. La pagina ya no esta en el bunker de la presa. Hay que sostenerlo.",
    image: "a0_convoy_ok.png",
  },
  {
    id: 4,
    code: "a0_convoy_no",
    title: "Papeles en la boveda",
    classification: "RESERVADO",
    reliability: "40",
    body: "Los papeles siguen en el bunker.",
    fragTitle: "Escaneo",
    fragText: "Los papeles siguen en la boveda del bunker.",
    image: "a0_convoy_no.png",
  },
  {
    id: 5,
    code: "a0_bunker_ok",
    title: "Cajon vacio",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "La pagina ya no esta en el bunker.",
    fragTitle: "Foto",
    fragText: "El cajon esta vacio. La antena al norte de Las Venturas tiene el registro. Hay que sacarlo, no callar la antena.",
    image: "a0_bunker_ok.png",
  },
  {
    id: 6,
    code: "a0_bunker_no",
    title: "Antena",
    classification: "RESERVADO",
    reliability: "40",
    body: "Hay que silenciar la antena.",
    fragTitle: "Foto",
    fragText: "Hay que silenciar la antena al norte de Las Venturas.",
    image: "a0_bunker_no.png",
  },
  {
    id: 7,
    code: "a0_antena_ok",
    title: "Autenticador FSMP",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "El sello del autenticador es viejo.",
    fragTitle: "Foto",
    fragText: "Autenticador viejo de la FSMP. El tecnico tiene que llegar vivo a Palomino.",
    image: "a0_antena_ok.png",
  },
  {
    id: 8,
    code: "a0_antena_no",
    title: "Tecnico",
    classification: "RESERVADO",
    reliability: "40",
    body: "El hombre vale vivo o muerto.",
    fragTitle: "Foto",
    fragText: "El tecnico vale vivo o muerto.",
    image: "a0_antena_no.png",
  },
  {
    id: 9,
    code: "a0_tecnico_ok",
    title: "Credenciales falsas",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "Serie corta, sin nombre.",
    fragTitle: "Foto",
    fragText: "Credenciales falsas, serie corta, sin el nombre. En Bayside no hay camion. Hay que sostener el paso.",
    image: "a0_tecnico_ok.png",
  },
  {
    id: 10,
    code: "a0_tecnico_no",
    title: "Columna de suministros",
    classification: "RESERVADO",
    reliability: "40",
    body: "Por la frontera pasa una columna.",
    fragTitle: "Foto",
    fragText: "Por Bayside pasa una columna de suministros.",
    image: "a0_tecnico_no.png",
  },
  {
    id: 11,
    code: "a0_frontera_ok",
    title: "Ruta vacia",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "No hubo camion en el paso.",
    fragTitle: "Foto",
    fragText: "La ruta quedo vacia. El galpon de Blueberry guarda la chapa del lote. El pueblo no se quema.",
    image: "a0_frontera_ok.png",
  },
  {
    id: 12,
    code: "a0_frontera_no",
    title: "Deposito",
    classification: "RESERVADO",
    reliability: "40",
    body: "El galpon de Blueberry es municion.",
    fragTitle: "Foto",
    fragText: "El galpon de Blueberry es un deposito de municion.",
    image: "a0_frontera_no.png",
  },
  {
    id: 13,
    code: "a0_blueberry_ok",
    title: "Patente del lote",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "La serie del lote es la de Land Act.",
    fragTitle: "Foto",
    fragText: "Patente del lote. En Easter Basin la caja es una pagina. El bote no se hunde.",
    image: "a0_blueberry_ok.png",
  },
  {
    id: 14,
    code: "a0_blueberry_no",
    title: "Bote de Easter Basin",
    classification: "RESERVADO",
    reliability: "40",
    body: "El bote saca armas o paga.",
    fragTitle: "Foto",
    fragText: "El bote de Easter Basin saca armas o paga.",
    image: "a0_blueberry_no.png",
  },
  {
    id: 15,
    code: "a0_easter_ok",
    title: "Hoja rota",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "Contratista externo. Ref. CERO.",
    fragTitle: "Escaneo",
    fragText: "Hoja rota. Contratista externo, ref. CERO. En Bone County no hay carga que robar.",
    image: "a0_easter_ok.png",
  },
  {
    id: 16,
    code: "a0_easter_no",
    title: "Columnas cargadas",
    classification: "RESERVADO",
    reliability: "40",
    body: "Las columnas del desierto van cargadas.",
    fragTitle: "Foto",
    fragText: "Las columnas del desierto van cargadas.",
    image: "a0_easter_no.png",
  },
  {
    id: 17,
    code: "a0_carretera_ok",
    title: "Camiones vacios",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "Los camiones van vacios. La nota tiene la direccion de la casa. Direccion pendiente.",
    fragTitle: "Foto",
    fragText: "Camiones vacios y la nota con la direccion de la casa. Adentro hay una nota. Direccion pendiente.",
    image: "a0_carretera_ok.png",
  },
  {
    id: 18,
    code: "a0_carretera_no",
    title: "Casa",
    classification: "RESERVADO",
    reliability: "40",
    body: "En la casa hay armas y plata. Direccion pendiente.",
    fragTitle: "Foto",
    fragText: "La casa es armas y plata. Direccion pendiente.",
    image: "a0_carretera_no.png",
  },
  {
    id: 19,
    code: "a0_casa_ok",
    title: "Memo",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "La nota explica la presa, los tres tonos y las credenciales.",
    fragTitle: "Foto",
    fragText: "El memo. En Market la copia no se rompe.",
    image: "a0_casa_ok.png",
  },
  {
    id: 20,
    code: "a0_casa_no",
    title: "Parte de Market",
    classification: "RESERVADO",
    reliability: "40",
    body: "Los papeles de Market son un parte para publicar o destruir.",
    fragTitle: "Foto",
    fragText: "Los papeles de Market son un parte de la coalicion para publicar o destruir.",
    image: "a0_casa_no.png",
  },
  {
    id: 21,
    code: "a0_market_ok",
    title: "La copia",
    classification: "RESTRINGIDO",
    reliability: "80",
    body: "La copia y el recorte con la mentira oficial.",
    fragTitle: "Foto",
    fragText: "La copia y el recorte. Fort Carson no se arrasa. Se sostiene la entrada.",
    image: "a0_market_ok.png",
  },
  {
    id: 22,
    code: "a0_market_no",
    title: "Columna de Fort Carson",
    classification: "RESERVADO",
    reliability: "40",
    body: "Hay que pegarle a la columna antes de que salga.",
    fragTitle: "Foto",
    fragText: "Hay que pegarle a la columna de la OTAN en Fort Carson antes de que salga.",
    image: "a0_market_no.png",
  },
];

const DOCS: Record<number, DemoDoc> = {};
for (const doc of ACT) {
  DOCS[doc.id] = {
    meta: [doc.code, doc.title, doc.classification, doc.reliability, "full", "1"],
    body: doc.body,
    fragments: [
      {
        order: 1,
        unlocked: true,
        title: doc.fragTitle,
        text: doc.fragText,
        image: `/odi-images/${doc.image}`,
      },
    ],
  };
}

function resolveDemoDoc(id: number) {
  const doc = DOCS[id];
  if (!doc) {
    H.denied(String(id));
    return;
  }
  H.doc(String(id), ...doc.meta);
  if (doc.body) H.chunk(String(id), "0", doc.body);
  for (const f of doc.fragments ?? []) {
    H.frag(String(id), String(f.order), String(doc.fragments!.length), f.unlocked ? "1" : "0", f.title, f.image ?? "");
    if (f.unlocked) H.chunk(String(id), String(f.order), f.text);
  }
  H.docEnd(String(id));
}

export function startOdiDemo() {
  enableOdiDemo(resolveDemoDoc);
  H.open("Operador", "WZ", "1", "ACTO 0", "CAP 1/4", "1");
  H.listBegin();
  for (const doc of ACT) {
    H.item(String(doc.id), "intel", doc.code, doc.title, doc.classification, doc.reliability, "full", "0", "Acto 0", "");
  }
  H.listEnd();
}
