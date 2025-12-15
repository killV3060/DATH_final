CREATE TYPE user_role AS ENUM ('BUYER', 'SELLER', 'ADMIN');
CREATE TYPE product_status AS ENUM ('active', 'inactive');
CREATE TYPE order_status AS ENUM (
  'PENDING', 
  'CONFIRMED', 
  'SHIPPED', 
  'COMPLETED', 
  'CANCELLED', 
  'PENDING_PAYMENT', 
  'PAYMENT_FAILED', 
  'PENDING_COD'
);
CREATE TYPE notification_type AS ENUM (
  'SYSTEM',
  'NEW_ORDER',
  'ORDER_STATUS_UPDATE',
  'NEW_REVIEW',
  'NEW_PRODUCT_FROM_SELLER',
  'MENTION'
);

-- =================================================================
-- UC01: AUTHENTICATION & UC07: MANAGE PROFILE
-- =================================================================
CREATE TABLE users (
  id SERIAL PRIMARY KEY,
  username VARCHAR(100) NOT NULL,
  email VARCHAR(255) UNIQUE NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  phone_number VARCHAR(20),
  avatar_url VARCHAR(255),
  default_address TEXT,
  
  "role" user_role NOT NULL DEFAULT 'BUYER',
  
  is_active BOOLEAN NOT NULL DEFAULT false,
  email_verification_token VARCHAR(255),
  
  password_reset_token VARCHAR(255),
  password_reset_expires TIMESTAMPTZ,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX idx_users_email ON users(email);


-- =================================================================
-- UC03: MANAGE PRODUCTS & UC02: DISCOVER
-- =================================================================
CREATE TABLE products (
  id SERIAL PRIMARY KEY,
  seller_id INTEGER NOT NULL REFERENCES users(id),
  name VARCHAR(255) NOT NULL,
  description TEXT,
  
  price DECIMAL(10, 2) NOT NULL CHECK (price >= 0),
  stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
  
  category VARCHAR(100),
  condition VARCHAR(50),
  
  status product_status NOT NULL DEFAULT 'active',
  
  review_count INTEGER NOT NULL DEFAULT 0,
  average_rating DECIMAL(3, 2) NOT NULL DEFAULT 0.00,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  
  fts_vector tsvector
);

CREATE INDEX idx_products_seller_id ON products(seller_id);
CREATE INDEX idx_products_category ON products(category);
CREATE INDEX idx_products_price ON products(price);
CREATE INDEX idx_products_created_at ON products(created_at);

CREATE INDEX idx_products_fts_vector ON products USING GIN(fts_vector);

CREATE OR REPLACE FUNCTION update_product_fts_vector()
RETURNS TRIGGER AS $$
BEGIN
  NEW.fts_vector :=
    setweight(to_tsvector('english', coalesce(NEW.name, '')), 'A') ||
    setweight(to_tsvector('english', coalesce(NEW.description, '')), 'B');
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_product_fts_update
BEFORE INSERT OR UPDATE ON products
FOR EACH ROW
EXECUTE FUNCTION update_product_fts_vector();


-- =================================================================
-- -- Product Images (supporting UC03)
-- =================================================================
CREATE TABLE product_images (
  id SERIAL PRIMARY KEY,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  image_url VARCHAR(255) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_product_images_product_id ON product_images(product_id);


-- =================================================================
-- -- Hashtags (supporting UC02 & UC03)
-- =================================================================
CREATE TABLE hashtags (
  id SERIAL PRIMARY KEY,
  tag VARCHAR(100) UNIQUE NOT NULL
);

CREATE UNIQUE INDEX idx_hashtags_tag ON hashtags(tag);

CREATE TABLE product_hashtags (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  hashtag_id INTEGER NOT NULL REFERENCES hashtags(id) ON DELETE CASCADE,
  PRIMARY KEY (product_id, hashtag_id)
);


-- =================================================================
-- -- UC04: PURCHASE (Cart)
-- =================================================================
CREATE TABLE cart_items (
  id SERIAL PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  
  -- Ensures a user has only one cart entry per product
  UNIQUE (user_id, product_id),
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_cart_items_user_id ON cart_items(user_id);


-- =================================================================
-- -- UC04: PURCHASE (Orders)
-- =================================================================
CREATE TABLE orders (
  id SERIAL PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id),
  
  -- -- Order details from UC04.3 & UC04.4
  shipping_address TEXT NOT NULL,
  phone_number VARCHAR(20) NOT NULL,
  payment_method VARCHAR(50) NOT NULL,
  note TEXT,
  
  total_amount DECIMAL(10, 2) NOT NULL,
  status order_status NOT NULL DEFAULT 'PENDING',
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_orders_user_id ON orders(user_id);
CREATE INDEX idx_orders_status ON orders(status);


-- =================================================================
-- Order Items (supporting UC04)
-- =================================================================
CREATE TABLE order_items (
  id SERIAL PRIMARY KEY,
  order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  
  product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
  
  quantity INTEGER NOT NULL,

  price_at_purchase DECIMAL(10, 2) NOT NULL,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_order_items_order_id ON order_items(order_id);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);


-- =================================================================
-- -- UC05: ENGAGE (Reviews & Q&A)
-- =================================================================
CREATE TABLE reviews (
  id SERIAL PRIMARY KEY,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE SET NULL, 

  order_item_id INTEGER REFERENCES order_items(id) ON DELETE SET NULL,
  
  parent_review_id INTEGER REFERENCES reviews(id) ON DELETE CASCADE,
  
  rating INTEGER CHECK (rating >= 1 AND rating <= 5),
  comment TEXT,
  
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_reviews_product_id ON reviews(product_id);
CREATE INDEX idx_reviews_user_id ON reviews(user_id);
CREATE INDEX idx_reviews_parent_review_id ON reviews(parent_review_id);


CREATE OR REPLACE FUNCTION update_product_rating()
RETURNS TRIGGER AS $$
BEGIN
  UPDATE products
  SET
    review_count = (
      SELECT COUNT(*) FROM reviews
      WHERE product_id = COALESCE(NEW.product_id, OLD.product_id) AND rating IS NOT NULL
    ),
    average_rating = (
      SELECT COALESCE(AVG(rating), 0) FROM reviews
      WHERE product_id = COALESCE(NEW.product_id, OLD.product_id) AND rating IS NOT NULL
    )
  WHERE
    id = COALESCE(NEW.product_id, OLD.product_id);
  
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_review_rating_update
AFTER INSERT OR UPDATE OR DELETE ON reviews
FOR EACH ROW
EXECUTE FUNCTION update_product_rating();


-- =================================================================
-- -- UC05: ENGAGE (Follows)
-- =================================================================
CREATE TABLE follows (
  follower_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seller_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
  
  PRIMARY KEY (follower_id, seller_id),
  CHECK (follower_id <> seller_id) 
);

CREATE INDEX idx_follows_seller_id ON follows(seller_id);


-- =================================S================================
-- -- UC06: NOTIFICATIONS
-- =================================================================
CREATE TABLE notifications (
  id SERIAL PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  
  type notification_type NOT NULL DEFAULT 'SYSTEM',
  message TEXT NOT NULL,
  
  -- Link to click on (e.g., /products/123)
  link_url VARCHAR(255),
  
  is_read BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_notifications_user_id_created_at ON notifications(user_id, created_at DESC);
CREATE INDEX idx_notifications_is_read ON notifications(is_read);