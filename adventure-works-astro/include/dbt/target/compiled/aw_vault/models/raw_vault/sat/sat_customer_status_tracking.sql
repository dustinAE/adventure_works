-- Status tracking satellite: khách CÓ MẶT ('I') hay ĐÃ BIẾN MẤT ('D') khỏi extract CRM.
-- automate_dv không có macro cho loại này nên viết tay.
--
-- CRM gửi extract ĐẦY ĐỦ mỗi ngày: khách bị xoá cứng chỉ đơn giản là không còn dòng nào.
-- Hub/sat không nhận được tín hiệu gì từ "sự vắng mặt", nên ở đây với mỗi extract mới ta hỏi:
-- trong số các khách ĐÃ TỪNG THẤY, ai có mặt, ai vắng?
-- Chỉ ghi khi trạng thái ĐỔI (I → D, hoặc D → I nếu khách quay lại).
-- is_deleted của dim_customer = trạng thái mới nhất là 'D'.
--
-- "Đã từng thấy" lấy từ CHÍNH BẢNG NÀY + batch mới, không lấy từ staging: stg_crm__customers có watermark
-- nên mỗi lần build chỉ chứa extract mới → khách đã bị xoá không còn dòng nào trong staging để mà "nhớ".


with seen as (
    select distinct customer_hk, load_datetime
    from "lab"."dev_raw_vault"."stg_crm__customers_hashed"
    
),

-- các extract chưa xử lý
loads as (
    select distinct load_datetime from seen
),

-- mọi khách đã biết: khách trong batch mới + khách đã có trong bảng
known as (
    select customer_hk, min(first_ldts) as first_ldts
    from (
        select customer_hk, load_datetime as first_ldts from seen
        
    ) k
    group by customer_hk
),

-- mỗi khách × mỗi extract mới kể từ khi khách xuất hiện: có mặt hay không?
observed as (
    select
        k.customer_hk,
        l.load_datetime,
        case when s.customer_hk is null then 'D' else 'I' end as status
    from known k
    join loads l on l.load_datetime >= k.first_ldts
    left join seen s on s.customer_hk = k.customer_hk and s.load_datetime = l.load_datetime
),



with_prev as (
    select
        o.*,
        
        lag(o.status) over (partition by o.customer_hk order by o.load_datetime)
         as prev_status
    from observed o
    
)

select
    customer_hk,
    status,
    load_datetime,
    'CRM.CUSTOMERS' as record_source
from with_prev
where prev_status is distinct from status