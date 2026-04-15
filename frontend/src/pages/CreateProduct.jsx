import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { createProduct } from '../api/products'

export default function CreateProduct() {
  const [form, setForm] = useState({ name: '', price: '' })
  const navigate = useNavigate()

  const handleSubmit = async (e) => {
    e.preventDefault()
    await createProduct({ name: form.name, price: parseFloat(form.price) })
    navigate('/')
  }

  return (
    <div>
      <h1>Add Product</h1>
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
        <button type="submit">Create</button>
      </form>
    </div>
  )
}
