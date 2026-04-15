import { useEffect, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { getProducts, deleteProduct } from '../api/products'

export default function ProductList() {
  const [products, setProducts] = useState([])
  const navigate = useNavigate()

  useEffect(() => {
    getProducts().then((res) => setProducts(res.data.data))
  }, [])

  const handleDelete = async (id) => {
    await deleteProduct(id)
    setProducts(products.filter((p) => p.ID !== id))
  }

  return (
    <div>
      <h1>Products</h1>
      <button onClick={() => navigate('/create')}>Add Product</button>
      <ul>
        {products.map((p) => (
          <li key={p.ID}>
            {p.name} — ${p.price}
            <button onClick={() => navigate(`/edit/${p.ID}`)}>Edit</button>
            <button onClick={() => handleDelete(p.ID)}>Delete</button>
          </li>
        ))}
      </ul>
    </div>
  )
}
