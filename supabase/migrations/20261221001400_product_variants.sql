alter table public.products
  add column parent_product_id uuid references public.products(id),
  add column variant_label text,
  add constraint product_variant_parent_not_self check (parent_product_id is null or parent_product_id<>id);
create index products_parent_idx on public.products(parent_product_id) where parent_product_id is not null;
