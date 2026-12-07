-- CafeterIA ESCOM: actualizacion de categorias y carga inicial de catalogo de productos.
-- Categorias oficiales: Comida Rapida, Bebidas, Dulces, Botanas y Postres.
-- Reejecutable sin duplicar productos existentes ni romper pedidos previos.

BEGIN;

-- 1. Crear o actualizar las 5 categorias solicitadas.
INSERT INTO public.categorias (slug, nombre, icono, orden, activa)
VALUES
  ('comida-rapida', 'Comida Rápida', '🍔', 1, true),
  ('bebidas', 'Bebidas', '🥤', 2, true),
  ('dulces', 'Dulces', '🍬', 3, true),
  ('botanas', 'Botanas', '🍿', 4, true),
  ('postres', 'Postres', '🧁', 5, true)
ON CONFLICT (slug) DO UPDATE
  SET nombre = EXCLUDED.nombre,
      icono = EXCLUDED.icono,
      orden = EXCLUDED.orden,
      activa = true;

-- 2. Reasignar productos que pertenecian a categorias anteriores (ej. desayunos, comidas)
--    hacia 'comida-rapida' para conservar historial y evitar errores de llave foranea.
UPDATE public.productos
SET categoria_id = (SELECT id FROM public.categorias WHERE slug = 'comida-rapida')
WHERE categoria_id IN (
  SELECT id
  FROM public.categorias
  WHERE slug NOT IN ('comida-rapida', 'bebidas', 'dulces', 'botanas', 'postres')
);

-- 3. Eliminar categorias antiguas que ya no tienen productos asociados.
DELETE FROM public.categorias
WHERE slug NOT IN ('comida-rapida', 'bebidas', 'dulces', 'botanas', 'postres')
  AND NOT EXISTS (
    SELECT 1 FROM public.productos p WHERE p.categoria_id = public.categorias.id
  );

-- 4. Insertar productos de ejemplo (solo si no existe ya uno con el mismo nombre).
WITH catalogo (slug_categoria, nombre, descripcion, precio, stock, dias_disponibles) AS (
  VALUES
    -- Comida Rapida
    ('comida-rapida', 'Torta de milanesa', 'Milanesa empanizada con frijoles, aguacate, jitomate, lechuga y chipotle.', 52.00::numeric(10,2), 18, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Torta cubana', 'Milanesa, jamón, salchicha, queso Oaxaca, aguacate y frijoles en telera calientita.', 65.00::numeric(10,2), 12, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Molletes con jamón', 'Dos medios bolillos con frijoles refritos, queso gratinado, jamón y pico de gallo.', 38.00::numeric(10,2), 20, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Sincronizada de jamón y queso', 'Tortillas de harina doradas rellenas de jamón de pavo, queso manchego y salsa.', 35.00::numeric(10,2), 22, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Chilaquiles verdes con pollo', 'Totopos bañados en salsa verde con pollo deshebrado, crema, queso y cebolla.', 58.00::numeric(10,2), 15, ARRAY[1,3,5]::smallint[]),
    ('comida-rapida', 'Hamburguesa clásica con queso', 'Carne a la plancha, queso amarillo, lechuga, jitomate, cebolla y aderezo.', 55.00::numeric(10,2), 16, ARRAY[2,4,5]::smallint[]),
    ('comida-rapida', 'Burrito de bistec con queso', 'Tortilla de harina grande con bistec asado, frijoles, queso fundido y salsa.', 54.00::numeric(10,2), 15, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Hot dog sencillo', 'Salchicha de pavo en pan suave con jitomate, cebolla, cátsup, mostaza y mayonesa.', 28.00::numeric(10,2), 25, ARRAY[1,2,3,4,5]::smallint[]),
    ('comida-rapida', 'Sándwich club de pollo', 'Pan tostado con pechuga de pollo, jamón, queso, lechuga, jitomate y mayonesa.', 45.00::numeric(10,2), 14, ARRAY[1,2,3,4,5]::smallint[]),

    -- Bebidas
    ('bebidas', 'Agua natural 600 ml', 'Botella de agua purificada bien fría.', 15.00::numeric(10,2), 40, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Agua fresca del día 500 ml', 'Agua fresca natural preparada al día (horchata, jamaica o limón).', 20.00::numeric(10,2), 30, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Café americano 12 oz', 'Café recién hecho, caliente y aromático para empezar tus clases.', 22.00::numeric(10,2), 35, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Capuchino caliente 12 oz', 'Espresso con leche espumada y un toque de canela.', 34.00::numeric(10,2), 25, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Refresco 600 ml', 'Refresco frío en botella de 600 ml.', 24.00::numeric(10,2), 35, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Jugo natural de naranja 500 ml', 'Jugo recién exprimido 100% natural.', 32.00::numeric(10,2), 20, ARRAY[1,2,3,4,5]::smallint[]),
    ('bebidas', 'Té helado de limón 500 ml', 'Bebida refrescante de té negro con limón bien fría.', 22.00::numeric(10,2), 28, ARRAY[1,2,3,4,5]::smallint[]),

    -- Dulces
    ('dulces', 'Mazapán gigante', 'Clásico dulce tradicional de cacahuate.', 10.00::numeric(10,2), 40, ARRAY[1,2,3,4,5]::smallint[]),
    ('dulces', 'Pulparindo clásico', 'Dulce de pulpa de tamarindo salado y enchilado.', 9.00::numeric(10,2), 45, ARRAY[1,2,3,4,5]::smallint[]),
    ('dulces', 'Chocolate Carlos V', 'Barra clásica de chocolate con leche.', 16.00::numeric(10,2), 35, ARRAY[1,2,3,4,5]::smallint[]),
    ('dulces', 'Gomitas enchiladas 100 g', 'Gomitas surtidas con chamoy y chile piquín.', 20.00::numeric(10,2), 30, ARRAY[1,2,3,4,5]::smallint[]),
    ('dulces', 'Paleta de caramelo con chile', 'Paleta dulce cubierta de chile piquín.', 10.00::numeric(10,2), 40, ARRAY[1,2,3,4,5]::smallint[]),
    ('dulces', 'Chicles de menta', 'Paquete de chicles sin azúcar sabor menta fresca.', 14.00::numeric(10,2), 35, ARRAY[1,2,3,4,5]::smallint[]),

    -- Botanas
    ('botanas', 'Papas fritas clásicas con sal', 'Papas crujientes listas para disfrutar entre clases.', 22.00::numeric(10,2), 30, ARRAY[1,2,3,4,5]::smallint[]),
    ('botanas', 'Nachos con queso y jalapeños', 'Totopos crujientes con queso cheddar caliente y rajas de jalapeño.', 36.00::numeric(10,2), 20, ARRAY[1,2,3,4,5]::smallint[]),
    ('botanas', 'Cacahuates japoneses 100 g', 'Cacahuates crujientes estilo japonés con limón y salsa al gusto.', 18.00::numeric(10,2), 32, ARRAY[1,2,3,4,5]::smallint[]),
    ('botanas', 'Palomitas acarameladas', 'Bolsa de palomitas recién hechas cubiertas con caramelo.', 20.00::numeric(10,2), 25, ARRAY[1,2,3,4,5]::smallint[]),
    ('botanas', 'Papas a la francesa', 'Porción de papas fritas recién hechas con cátsup y queso opcional.', 38.00::numeric(10,2), 18, ARRAY[1,2,3,4,5]::smallint[]),
    ('botanas', 'Chicharrones preparados', 'Chicharrón de harina con col, crema, cueritos, jitomate, aguacate y salsa.', 30.00::numeric(10,2), 18, ARRAY[1,3,5]::smallint[]),

    -- Postres
    ('postres', 'Gelatina de mosaico', 'Vaso de gelatina de colores con base cremosa de tres leches.', 22.00::numeric(10,2), 20, ARRAY[1,2,3,4,5]::smallint[]),
    ('postres', 'Flan napolitano', 'Rebanada individual de flan casero con caramelo.', 28.00::numeric(10,2), 16, ARRAY[1,2,3,4,5]::smallint[]),
    ('postres', 'Pay de queso con zarzamora', 'Rebanada cremosa de cheesecake con mermelada de zarzamora.', 35.00::numeric(10,2), 14, ARRAY[1,2,3,4,5]::smallint[]),
    ('postres', 'Brownie de chocolate', 'Cuadro suave de brownie artesanal con chispas de chocolate.', 26.00::numeric(10,2), 20, ARRAY[1,2,3,4,5]::smallint[]),
    ('postres', 'Panqué de elote', 'Porción tibia y esponjosa de panqué de elote casero.', 24.00::numeric(10,2), 18, ARRAY[2,4,5]::smallint[]),
    ('postres', 'Galletas con chispas de chocolate (3 pzas)', 'Tres galletas horneadas suaves con chispas de chocolate.', 25.00::numeric(10,2), 24, ARRAY[1,2,3,4,5]::smallint[])
)
INSERT INTO public.productos (
  categoria_id,
  nombre,
  descripcion,
  precio,
  stock,
  disponible,
  dias_disponibles
)
SELECT
  c.id,
  cat.nombre,
  cat.descripcion,
  cat.precio,
  cat.stock,
  true,
  cat.dias_disponibles
FROM catalogo cat
JOIN public.categorias c ON c.slug = cat.slug_categoria
WHERE NOT EXISTS (
  SELECT 1
  FROM public.productos p
  WHERE lower(btrim(p.nombre)) = lower(btrim(cat.nombre))
);

COMMIT;
