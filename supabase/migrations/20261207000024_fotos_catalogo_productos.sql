-- CafeterIA ESCOM: actualizacion de fotografias reales (verificadas HTTP 200)
-- para los 34 productos del catalogo.
-- Respeta cualquier foto personalizada subida por el administrador al bucket fotos-productos.
-- Reejecutable.

BEGIN;

WITH fotos (nombre, imagen_url) AS (
  VALUES
    -- Comida Rapida
    ('Torta de milanesa', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/e3/Torta_de_milanesa.jpg/960px-Torta_de_milanesa.jpg'),
    ('Torta cubana', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/e9/TortaCubanaOpen.JPG/960px-TortaCubanaOpen.JPG'),
    ('Molletes con jamón', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/05/Molletes_mexicanos.jpg/960px-Molletes_mexicanos.jpg'),
    ('Sincronizada de jamón y queso', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/96/Sincronizada_mexicana.jpg/960px-Sincronizada_mexicana.jpg'),
    ('Chilaquiles verdes con pollo', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a6/Chilaquiles_verdes_con_pollo.jpg/960px-Chilaquiles_verdes_con_pollo.jpg'),
    ('Hamburguesa clásica con queso', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/58/190524-classic-american-cheeseburger-ew-207p.jpg/960px-190524-classic-american-cheeseburger-ew-207p.jpg'),
    ('Burrito de bistec con queso', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/2e/Beef_birria_burrito_with_sauces_to_taste.jpg/960px-Beef_birria_burrito_with_sauces_to_taste.jpg'),
    ('Hot dog sencillo', 'https://upload.wikimedia.org/wikipedia/commons/d/d9/Hot_dog_3.jpg'),
    ('Sándwich club de pollo', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/dc/Club_sandwich%28including_egg%2C_ham%2C_chicken%29.jpg/960px-Club_sandwich%28including_egg%2C_ham%2C_chicken%29.jpg'),

    -- Bebidas
    ('Agua natural 600 ml', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/ad/Bottle_of_Water.jpg/960px-Bottle_of_Water.jpg'),
    ('Agua fresca del día 500 ml', 'https://upload.wikimedia.org/wikipedia/commons/f/fd/Vaso_de_horchata.png'),
    ('Café americano 12 oz', 'https://images.unsplash.com/photo-1514432324607-a09d9b4aefdd?w=600'),
    ('Capuchino caliente 12 oz', 'https://images.unsplash.com/photo-1534778101976-62847782c213?w=600'),
    ('Refresco 600 ml', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/5e/Coca_cola_glass.jpg/960px-Coca_cola_glass.jpg'),
    ('Jugo natural de naranja 500 ml', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/8/8c/Glass_of_Fresh_Orange_Juice.jpg/960px-Glass_of_Fresh_Orange_Juice.jpg'),
    ('Té helado de limón 500 ml', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/ca/Iced_Tea_with_Lemon%2C_First_Watch%2C_Melbourne%2C_Florida.jpg/960px-Iced_Tea_with_Lemon%2C_First_Watch%2C_Melbourne%2C_Florida.jpg'),

    -- Dulces
    ('Mazapán gigante', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b2/Mazapan_de_la_rosa-2.jpg/960px-Mazapan_de_la_rosa-2.jpg'),
    ('Pulparindo clásico', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/f/f5/Checolines_Tamarindo_Confitado-_Mexican_Tamarind_Candy.jpg/960px-Checolines_Tamarindo_Confitado-_Mexican_Tamarind_Candy.jpg'),
    ('Chocolate Carlos V', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b9/Toms_Guldbarre_Chocolate_Bar_In_Pieces.jpg/960px-Toms_Guldbarre_Chocolate_Bar_In_Pieces.jpg'),
    ('Gomitas enchiladas 100 g', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/1d/Dulces_en_el_mercado_Roma.jpg/960px-Dulces_en_el_mercado_Roma.jpg'),
    ('Paleta de caramelo con chile', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/a4/Transparent_film_wrapped_swirl_lollipop.jpg/960px-Transparent_film_wrapped_swirl_lollipop.jpg'),
    ('Chicles de menta', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/d/de/Wrigley%27s_Cool_Air_Chewing_Gum.jpg/960px-Wrigley%27s_Cool_Air_Chewing_Gum.jpg'),

    -- Botanas
    ('Papas fritas clásicas con sal', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/6/69/Potato-Chips.jpg/960px-Potato-Chips.jpg'),
    ('Nachos con queso y jalapeños', 'https://upload.wikimedia.org/wikipedia/commons/7/78/Nachos_with_Melted_Cheese%2C_Jalapenos%2C_and_Tasty_Toppings.jpg'),
    ('Cacahuates japoneses 100 g', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/57/Japanese-style_crispy_peanuts.jpg/960px-Japanese-style_crispy_peanuts.jpg'),
    ('Palomitas acarameladas', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/9/9b/Caramel_Popcorn_%2832402585090%29.jpg/960px-Caramel_Popcorn_%2832402585090%29.jpg'),
    ('Papas a la francesa', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/5/53/French_Fries_with_Ketchup_01.jpg/960px-French_Fries_with_Ketchup_01.jpg'),
    ('Chicharrones preparados', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/46/Chicharr%C3%B3n_preparado.jpg/960px-Chicharr%C3%B3n_preparado.jpg'),

    -- Postres
    ('Gelatina de mosaico', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/2/23/Mosaic_gelatin.jpg/960px-Mosaic_gelatin.jpg'),
    ('Flan napolitano', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/0/0b/Flan_napolitano.png/960px-Flan_napolitano.png'),
    ('Pay de queso con zarzamora', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/4/40/Berry_Cheesecake_%287263633496%29.jpg/960px-Berry_Cheesecake_%287263633496%29.jpg'),
    ('Brownie de chocolate', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/e/e0/Chocolate_brownie_darkC.jpg/960px-Chocolate_brownie_darkC.jpg'),
    ('Panqué de elote', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/b/b1/Pan_de_elote.jpg/960px-Pan_de_elote.jpg'),
    ('Galletas con chispas de chocolate (3 pzas)', 'https://thumb.wikimedia.org/wikipedia/commons/thumb/1/16/Choc-Chip-Cookie.jpg/960px-Choc-Chip-Cookie.jpg')
)
UPDATE public.productos p
SET imagen_url = f.imagen_url,
    updated_at = now()
FROM fotos f
WHERE lower(btrim(p.nombre)) = lower(btrim(f.nombre))
  AND (
    p.imagen_url IS NULL
    OR btrim(p.imagen_url) = ''
    OR p.imagen_url NOT LIKE '%/storage/v1/object/public/fotos-productos/%'
  );

COMMIT;
