-- включаем проверку внешних ключей
-- SQLite по умолчанию не проверяет внешние ключи
PRAGMA foreign_keys = ON;

-- HUBS

-- Таблица клиентов с типом сегмента (Consumer, Corporate, Home Office)
CREATE TABLE IF NOT EXISTS h_customer (
-- автоматически генерирует уникальные хэш-ключи
  hk_customer_key INTEGER PRIMARY KEY AUTOINCREMENT,
  -- bk_customer_id: уникальный идентификатор клиента (бизнес-ключ)
  bk_customer_id TEXT NOT NULL UNIQUE,
  segment_type TEXT,
  -- dts_load: время первой загрузки записи
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  -- rec_source: источник данных (например, 'superstore_csv', 'api', 'erp')
  rec_source TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_h_customer_bk ON h_customer(bk_customer_id);

-- Таблица: географические локации (город, штат, регион)
CREATE TABLE IF NOT EXISTS h_location (
  hk_location_key INTEGER PRIMARY KEY AUTOINCREMENT,
  bk_location_id TEXT NOT NULL UNIQUE,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_h_location_bk ON h_location(bk_location_id);

-- Тут таблица, которая хранит товары с их классификацией
CREATE TABLE IF NOT EXISTS h_product (
  hk_product_key INTEGER PRIMARY KEY AUTOINCREMENT,
  bk_product_id TEXT NOT NULL UNIQUE,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_h_product_bk ON h_product(bk_product_id);

-- Таблица: заголовки заказов (метаинформация о каждой продаже)
CREATE TABLE IF NOT EXISTS h_order_header (
  hk_order_key INTEGER PRIMARY KEY AUTOINCREMENT,
  bk_order_id TEXT NOT NULL UNIQUE,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_h_order_header_bk ON h_order_header(bk_order_id);

-- Таблица-справочник способов доставки
CREATE TABLE IF NOT EXISTS h_shipment_mode (
  hk_shipment_mode_key INTEGER PRIMARY KEY AUTOINCREMENT,
  bk_shipment_mode_id TEXT NOT NULL UNIQUE,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_h_shipment_mode_bk ON h_shipment_mode(bk_shipment_mode_id);

-- LINKS, связывают Хабы и отслеживают отношения между ними

-- Связь: какие клиенты в каких локациях совершали покупки
-- Позволяет отслеживать географическое распределение клиентов
CREATE TABLE IF NOT EXISTS l_customer_location (
  hk_customer_location_key INTEGER PRIMARY KEY AUTOINCREMENT,
  hk_customer_key INTEGER NOT NULL,
  hk_location_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL,
  FOREIGN KEY (hk_customer_key) REFERENCES h_customer(hk_customer_key),
  FOREIGN KEY (hk_location_key) REFERENCES h_location(hk_location_key),
-- одна пара клиент-локация может появиться несколько раз, 
-- но уникальна по (клиент, локация, дата)
-- тут и далее - UNIQUE будет использоваться для предотвращения дубликатов
  UNIQUE(hk_customer_key, hk_location_key, dts_load)
);

CREATE INDEX IF NOT EXISTS idx_l_cust_loc_customer ON l_customer_location(hk_customer_key);
CREATE INDEX IF NOT EXISTS idx_l_cust_loc_location ON l_customer_location(hk_location_key);

-- Связь: какие товары покупают клиенты
-- Позволяет анализировать предпочтения клиентов по товарам
CREATE TABLE IF NOT EXISTS l_customer_product (
  hk_customer_product_key INTEGER PRIMARY KEY AUTOINCREMENT,
  hk_customer_key INTEGER NOT NULL,
  hk_product_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL,
  FOREIGN KEY (hk_customer_key) REFERENCES h_customer(hk_customer_key),
  FOREIGN KEY (hk_product_key) REFERENCES h_product(hk_product_key),
  UNIQUE(hk_customer_key, hk_product_key, dts_load)
);

CREATE INDEX IF NOT EXISTS idx_l_cust_prod_customer ON l_customer_product(hk_customer_key);
CREATE INDEX IF NOT EXISTS idx_l_cust_prod_product ON l_customer_product(hk_product_key);


-- Центральная связь: полный контекст одной транзакции продажи
-- Связывает: заказ + клиент + товар + локация + способ доставки
-- главная многоуровневая связь
CREATE TABLE IF NOT EXISTS l_order_customer_product_location (
  hk_order_detail_key INTEGER PRIMARY KEY AUTOINCREMENT,
  hk_order_key INTEGER NOT NULL,
  hk_customer_key INTEGER NOT NULL,
  hk_product_key INTEGER NOT NULL,
  hk_location_key INTEGER NOT NULL,
  hk_shipment_mode_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  rec_source TEXT NOT NULL,
  FOREIGN KEY (hk_order_key) REFERENCES h_order_header(hk_order_key),
  FOREIGN KEY (hk_customer_key) REFERENCES h_customer(hk_customer_key),
  FOREIGN KEY (hk_product_key) REFERENCES h_product(hk_product_key),
  FOREIGN KEY (hk_location_key) REFERENCES h_location(hk_location_key),
  FOREIGN KEY (hk_shipment_mode_key) REFERENCES h_shipment_mode(hk_shipment_mode_key)
);

CREATE INDEX IF NOT EXISTS idx_l_order_detail_order ON l_order_customer_product_location(hk_order_key);
CREATE INDEX IF NOT EXISTS idx_l_order_detail_customer ON l_order_customer_product_location(hk_customer_key);
CREATE INDEX IF NOT EXISTS idx_l_order_detail_product ON l_order_customer_product_location(hk_product_key);
CREATE INDEX IF NOT EXISTS idx_l_order_detail_location ON l_order_customer_product_location(hk_location_key);
CREATE INDEX IF NOT EXISTS idx_l_order_detail_shipment ON l_order_customer_product_location(hk_shipment_mode_key);

-- SATELLITES
-- Реализуют SCD Type 2: версионирование атрибутов по времени
-- dts_end = NULL означает актуальную версию


-- Город, штат, почтовый индекс, страна, регион
-- Если адрес изменился, добавляется новая строка с dts_end
CREATE TABLE IF NOT EXISTS s_location_details (
  hk_location_key INTEGER NOT NULL,
-- начало действия этой версии  
  dts_load TIMESTAMP NOT NULL,
-- конец действия версии (NULL для текущей версии)
  dts_end TIMESTAMP,
-- хэш всех атрибутов для быстрого обнаружения изменений
  hk_diff TEXT,
  city TEXT NOT NULL,
  state TEXT NOT NULL,
  postal_code TEXT,
  country TEXT NOT NULL,
  region TEXT,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_location_key, dts_load),
  FOREIGN KEY (hk_location_key) REFERENCES h_location(hk_location_key)
);

-- индекс для быстрого поиска актуальных записей - dts_end IS NULL
CREATE INDEX IF NOT EXISTS idx_s_location_dts_end ON s_location_details(dts_end)
  WHERE dts_end IS NULL;

-- о клиенте: тип сегмента, описание
-- Если сегмент клиента изменился (Consumer → Corporate и т.д.)
CREATE TABLE IF NOT EXISTS s_customer_details (
  hk_customer_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL,
  dts_end TIMESTAMP,
  hk_diff TEXT,
  segment_name TEXT NOT NULL,
  segment_description TEXT,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_customer_key, dts_load),
  FOREIGN KEY (hk_customer_key) REFERENCES h_customer(hk_customer_key)
);

CREATE INDEX IF NOT EXISTS idx_s_customer_dts_end ON s_customer_details(dts_end)
  WHERE dts_end IS NULL;

-- Категория, подкатегория, описание товара
CREATE TABLE IF NOT EXISTS s_product_details (
  hk_product_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL,
  dts_end TIMESTAMP,
  hk_diff TEXT,
  category TEXT NOT NULL,
  sub_category TEXT NOT NULL,
  product_description TEXT,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_product_key, dts_load),
  FOREIGN KEY (hk_product_key) REFERENCES h_product(hk_product_key)
);

CREATE INDEX IF NOT EXISTS idx_s_product_dts_end ON s_product_details(dts_end)
  WHERE dts_end IS NULL;

-- Способы доставки товара: название и описание. 
-- История: изменение условий доставки
CREATE TABLE IF NOT EXISTS s_shipment_mode_details (
  hk_shipment_mode_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL,
  dts_end TIMESTAMP,
  hk_diff TEXT,
  shipment_mode_name TEXT NOT NULL,
  shipment_mode_description TEXT,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_shipment_mode_key, dts_load),
  FOREIGN KEY (hk_shipment_mode_key) REFERENCES h_shipment_mode(hk_shipment_mode_key)
);

CREATE INDEX IF NOT EXISTS idx_s_shipment_dts_end ON s_shipment_mode_details(dts_end)
  WHERE dts_end IS NULL;
-- Дата заказа, статус (новый/выполнен/отменён), история - если меняется статус
CREATE TABLE IF NOT EXISTS s_order_header_details (
  hk_order_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL,
  dts_end TIMESTAMP,
  hk_diff TEXT,
  order_date DATE,
  order_status TEXT,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_order_key, dts_load),
  FOREIGN KEY (hk_order_key) REFERENCES h_order_header(hk_order_key)
);

CREATE INDEX IF NOT EXISTS idx_s_order_header_dts_end ON s_order_header_details(dts_end)
  WHERE dts_end IS NULL;

-- финансовые метрики каждой строки заказа
-- связана с многоуровневой связью l_order_customer_product_location
-- Содержит: sales_amount, quantity, discount, profit

CREATE TABLE IF NOT EXISTS s_order_line_metrics (
  hk_order_detail_key INTEGER NOT NULL,
  dts_load TIMESTAMP NOT NULL,
  dts_end TIMESTAMP,
  hk_diff TEXT,
  sales_amount REAL NOT NULL,
  quantity INTEGER NOT NULL,
  discount_rate REAL NOT NULL DEFAULT 0.0,
  profit_amount REAL NOT NULL,
  unit_price REAL NOT NULL,
  rec_source TEXT NOT NULL,
  PRIMARY KEY (hk_order_detail_key, dts_load),
  FOREIGN KEY (hk_order_detail_key) REFERENCES l_order_customer_product_location(hk_order_detail_key),
-- Ограничения целостности: не допускать отрицательные значения
-- деньги и скидки не могут быть отрицательными :)
  CHECK (sales_amount >= 0),
  CHECK (quantity >= 0),
  CHECK (discount_rate >= 0 AND discount_rate <= 1),
  CHECK (unit_price >= 0)
);

CREATE INDEX IF NOT EXISTS idx_s_order_metrics_dts_end ON s_order_line_metrics(dts_end)
  WHERE dts_end IS NULL;