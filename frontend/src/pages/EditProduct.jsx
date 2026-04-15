import { useEffect, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { getProduct, updateProduct } from '../api/products'

export default function EditProduct() {
  const { id } = useParams()
  const [form, setForm] = useState({ name: '', price: '' })
  const navigate = useNavigate()

  useEffect(() => {
    getProduct(id).then((res) => {
      const p = res.data.data
      setForm({ name: p.name, price: p.price })
    })
  }, [id])

  const handleSubmit = async (e) => {
    e.preventDefault()
    await updateProduct(id, { name: form.name, price: parseFloat(form.price) })
    navigate('/')
  }

  return (
    <div>
      <h1>Edit Product</h1>
      <form onSubmit={handleSubmit}>
        <input
          placeholder="Name"
          value={form.name}
          onChange={(e) => setForm({ ...form, name: e.target.value })}
        />
        <input
          placeholder="Price"
          type="number"
          value={form.price}
          onChange={(e) => setForm({ ...form, price: e.target.value })}
        />
        <button type="submit">Update</button>
      </form>
    </div>
  )
}
